#!/bin/sh
# Fails when the string catalogs are out of step with the source, for each
# language of CFBundleLocalizations in the generated Info.plist but English:
# - Localizable.xcstrings: a string the compiler extracts that lacks one of
#   them, a translation that is empty, marked unfinished, or has other
#   placeholders (%@, %lld) than the English text, an entry for text that is
#   gone, or an entry added by hand, which Xcode never marks as gone;
# - InfoPlist.xcstrings: an entry for a key Info.plist doesn't have, or a
#   permission text (a *UsageDescription key) that lacks one of them.
# Xcode's export syncs the catalogs with the source, in place and
# re-sorted, so they are checked after it and then put back as they were.
# Run after `xcodegen generate`. Extra arguments go to xcodebuild, such as
# CI's package flags.
set -eu

cd "$(dirname "$0")/.."
catalogs="Sources/Resources/Localizable.xcstrings Sources/Resources/InfoPlist.xcstrings"
work=$(mktemp -d)
for catalog in $catalogs; do
    cp "$catalog" "$work/$(basename "$catalog")"
done
trap 'for catalog in $catalogs; do cp "$work/$(basename "$catalog")" "$catalog"; done; rm -rf "$work"' EXIT

languages=$(plutil -extract CFBundleLocalizations json -o - Generated/Info.plist |
    python3 -I -c 'import json, sys; print(" ".join(code for code in json.load(sys.stdin) if code != "en"))')
export_languages=""
for language in $languages; do
    export_languages="$export_languages -exportLanguage $language"
done

if ! xcodebuild -exportLocalizations \
    -project RDPeek.xcodeproj \
    -scheme RDPeek \
    -derivedDataPath DerivedData \
    -localizationPath "$work/export" \
    $export_languages \
    "$@" >"$work/export.log" 2>&1; then
    cat "$work/export.log"
    exit 1
fi

python3 -I - Sources/Resources Generated/Info.plist $languages <<'EOF'
import json
import plistlib
import re
import sys

resources, info_plist_path, languages = sys.argv[1], sys.argv[2], sys.argv[3:]


def load(name):
    return json.load(open(f"{resources}/{name}", encoding="utf-8"))["strings"]


def missing_languages(entry):
    return [code for code in languages if code not in entry.get("localizations", {})]


def string_units(node):
    """The translations under a language: one, or one per plural or device."""
    if isinstance(node, dict):
        if "stringUnit" in node:
            yield node["stringUnit"]
        for name, child in node.items():
            if name != "stringUnit":
                yield from string_units(child)


def placeholders(text):
    """The type of each argument by its position: %2$@ takes the second."""
    found = {}
    for position, kind in re.findall(r"%(?:(\d+)\$)?([-+#0-9.]*(?:hh|h|ll|l|q|z|t|j)?[@diuoxXfeEgGaAcCsSp])", text.replace("%%", "")):
        found[int(position) if position else len(found) + 1] = kind
    return found


def translation_problems(key, entry):
    localizations = entry.get("localizations", {})
    source = next((unit["value"] for unit in string_units(localizations.get("en", {}))), key)
    for code in languages:
        for unit in string_units(localizations.get(code, {})):
            if not unit.get("value", "").strip():
                yield f"Empty {code} for: {key!r}"
            elif unit.get("state") != "translated":
                yield f"Unfinished {code} ({unit.get('state')}) for: {key!r}"
            elif "variations" not in localizations[code] and placeholders(unit["value"]) != placeholders(source):
                yield f"Other placeholders than the English text in {code} for: {key!r}"


problems = []
strings = load("Localizable.xcstrings")
for key, entry in strings.items():
    state = entry.get("extractionState")
    if state == "stale":
        problems.append(f"Entry for text no longer in the source: {key!r}")
    elif state == "manual":
        problems.append(f"Entry added by hand, which Xcode never marks unused: {key!r}")
    elif entry.get("shouldTranslate", True) and missing_languages(entry):
        problems.append(f"No {', '.join(missing_languages(entry))} for: {key!r}")
    elif entry.get("shouldTranslate", True):
        problems += translation_problems(key, entry)

with open(info_plist_path, "rb") as info_plist:
    info_keys = set(plistlib.load(info_plist))
for key, entry in load("InfoPlist.xcstrings").items():
    if entry.get("extractionState") == "stale" or key not in info_keys:
        problems.append(f"InfoPlist entry for a key Info.plist doesn't have: {key!r}")
    elif key.endswith("UsageDescription") and missing_languages(entry):
        problems.append(f"No {', '.join(missing_languages(entry))} for the permission text {key!r}")

for problem in problems:
    print(problem)
if problems:
    print(f"{len(problems)} catalog problem(s); see the Localization notes in AGENTS.md.")
    sys.exit(1)
print(f"Catalogs in step with the source: {len(strings)} strings, each in {', '.join(languages)}.")
EOF
