<p align="center">
  <img src="Sources/Resources/AppIcon.svg" width="128" alt="The RDPeek icon: a frosted-glass window with a warm desktop peeking from behind">
</p>

# RDPeek

A native macOS remote desktop client built on
[RDPKit](https://github.com/steelbrain/RDPKit) — pure Swift,
lightweight, and Mac-first.

- **Connection Center** — a searchable grid of saved PCs with per-device
  gradient tiles, play-to-connect, context menus, and sort by name or
  recent use
- **Full-bleed sessions** — edge-to-edge video under a transparent titlebar,
  with an animated connecting overlay, a status pill, and a session menu
- **Hardware-decoded video** — H.264 (AVC420/AVC444) via VideoToolbox,
  presented on the display link for smooth pacing
- **No resolution fiddling** — the remote desktop starts at your screen's
  size and follows the window as you resize, HiDPI aware
- **Multiple remote displays** — view all of a remote desktop's displays
  or only the ones you pick, laid out as on the remote
- **Your keyboard, their shortcuts** — while a session has focus, ⌘ and ⌃
  chords go to the remote desktop (⌘ maps to the Windows key, so ⌘R is
  Win+R), and modifier state survives focus changes without sticking
- **Clipboard both ways** — text and files, shared for the whole session or
  for 30 seconds at a time
- **Shared folders** — folders of your Mac, chosen for each PC, that its
  sessions can open as drives
- **RemoteApp** — a PC can open one program instead of its desktop, with
  the program's windows among your Mac's own; off until you turn it on in
  the PC's settings
- **Remote audio** — optional RDPSND playback
- **Credentials done right** — passwords live in your Keychain (or in
  memory for the current run only), and sessions that need a password
  ask with an in-window sign-in instead of failing
- **Sandboxed** — RDPeek runs in the App Sandbox with outgoing network
  access only, and reaches just the files you copy to the clipboard and
  the folders you share with a PC
- **Stats for Nerds** — a full protocol and rendering diagnostics window,
  plus an in-session performance overlay chip

## Install

Install with [Homebrew](https://brew.sh):

```sh
brew install --cask steelbrain/tap/rdpeek
```

Or download the latest signed and notarized build from
[Releases](https://github.com/steelbrain/RDPeek/releases/latest).
Requires macOS 14.0 or later. Free and open source. In English, French,
Italian, Japanese, Portuguese (Brazil), Russian, Simplified Chinese and
Spanish; it follows the Mac's language, and Settings switches between
them.

## Using the App

1. Click **Add PC** (or press **⌘N**) and enter a host. Name, credentials,
   clipboard, and audio are all optional and editable later.
2. **Double-click a card** (or hover and hit the play button, or select it
   and press **Return**) to connect. If no password is stored, the session
   window asks you to sign in.
3. The session window opens maximized, unless the PC opens a program; the
   remote desktop re-fits whenever you resize the window. The **⋯ menu** in the titlebar holds clipboard,
   audio, and display controls, the performance overlay, and Stats for
   Nerds. A remote desktop with several displays keeps its own layout;
   choose the ones to show under **Displays** in that menu.

Press **⌘?** in the app for the full shortcut list and usage details.

## Building from Source

Requirements: Xcode 26+ (Swift 6.2) and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the project
(the `.xcodeproj` is not committed, except its `Package.resolved`).

```sh
xcodegen generate
xcodebuild -project RDPeek.xcodeproj -scheme RDPeek \
  -destination 'platform=macOS' -derivedDataPath DerivedData build
open "DerivedData/Build/Products/Debug/RDPeek.app"
```

Or open `RDPeek.xcodeproj` in Xcode after generating and run the `RDPeek`
scheme. Run the test suite with `xcodebuild test` using the same flags;
warnings are errors, and `swiftlint lint --strict` must stay clean. CI runs
lint, an unsigned build, the tests, a check for unused code, and checks that
the app's and the website's strings are translated, on pushes to `main` and
on pull requests. [AGENTS.md](AGENTS.md) has the command for each.

## Project Layout

```text
project.yml               XcodeGen manifest (app + unhosted unit-test bundle)
Sources/App/              App entry, scenes, commands, settings, theme
Sources/ConnectionCenter/ Device grid, cards, editor sheet, list model
Sources/Session/          Session window, view controller, canvas, HUD
Sources/Diagnostics/      Stats for Nerds window
Sources/Storage/          Device profiles, Keychain passwords and client
                          licenses, in-memory password cache, trusted certs
Sources/Resources/        Asset catalog and the app-icon pipeline
Tests/                    Unit tests (stores, session gating, clipboard
                          toasts, display policy)
website/                  rdpeek.com (Next.js, deployed on Vercel)
```

The connection, clipboard, display-control, audio, and credential logic in
`Sources/Session` is adapted from RDPKit's example client, the reference
implementation: each connection attempt runs on RDPKit's `RDPLiveSession`,
and the input view, video view, frame presenter and pasteboard bridge come
from RDPKitAppKit.

Contributing? [AGENTS.md](AGENTS.md) documents the conventions this repo
holds itself to — layer boundaries, build and lint gates, and commit style.

## License

MIT. See [LICENSE](LICENSE).
