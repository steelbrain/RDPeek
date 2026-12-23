import Foundation

/// The language the app shows itself in: the Mac's, or one picked in
/// Settings. A picked language is stored as the app's own `AppleLanguages`,
/// which macOS reads as the app starts, so a change shows after a relaunch.
enum AppLanguage: String, CaseIterable, Identifiable {
    /// The Mac's language, or the one System Settings sets for the app.
    case system
    case english = "en"
    // The rest in the order of their English names. Each raw value is the
    // localization's code, as CFBundleLocalizations in project.yml lists it.
    case chineseSimplified = "zh-Hans"
    case french = "fr"
    case italian = "it"
    case japanese = "ja"
    case portugueseBrazil = "pt-BR"
    case russian = "ru"
    case spanish = "es"

    static let defaultsKey = "app-language"
    /// What macOS goes by. Written for a picked language only, and removed
    /// again only when the app wrote it, so a language System Settings set
    /// for the app stays.
    static let systemLanguagesKey = "AppleLanguages"
    /// Set once `restoreAfterSandboxMigration` has run.
    static let sandboxMigrationKey = "app-language-sandbox-migrated"

    var id: String { rawValue }

    /// Each language is named in itself, so it can be found from any other.
    var title: String {
        switch self {
        case .system: String(localized: "System")
        case .english: "English"
        case .chineseSimplified: "简体中文"
        case .french: "Français"
        case .italian: "Italiano"
        case .japanese: "日本語"
        case .portugueseBrazil: "Português (Brasil)"
        case .russian: "Русский"
        case .spanish: "Español"
        }
    }

    /// The language picked in Settings; the Mac's until one is, or when
    /// what is stored is no language. A pick counts only while it is still
    /// what macOS goes by: once System Settings sets another language for
    /// the app, or removes it, the app follows that, and so does this.
    static func current(defaults: UserDefaults = .standard) -> AppLanguage {
        guard let picked = defaults.string(forKey: defaultsKey).flatMap(AppLanguage.init(rawValue:)),
              defaults.stringArray(forKey: systemLanguagesKey)?.first == picked.rawValue
        else {
            return .system
        }
        return picked
    }

    /// Stores the choice for the next launch.
    func store(in defaults: UserDefaults = .standard) {
        let previous = AppLanguage.current(defaults: defaults)
        switch self {
        case .system:
            if previous != .system {
                defaults.removeObject(forKey: AppLanguage.systemLanguagesKey)
            }
            defaults.removeObject(forKey: AppLanguage.defaultsKey)
        default:
            defaults.set([rawValue], forKey: AppLanguage.systemLanguagesKey)
            defaults.set(rawValue, forKey: AppLanguage.defaultsKey)
        }
    }

    /// Puts back the picked language once, on the first launch in the App
    /// Sandbox: macOS copies the app's preferences into its container
    /// without `AppleLanguages`. Only once, as later a missing one means
    /// System Settings removed it, which `current(defaults:)` follows.
    static func restoreAfterSandboxMigration(
        defaults: UserDefaults = .standard,
        domainName: String? = Bundle.main.bundleIdentifier
    ) {
        guard defaults.bool(forKey: sandboxMigrationKey) == false else {
            return
        }
        defaults.set(true, forKey: sandboxMigrationKey)
        // The app's own value only: a plain read falls through to the Mac's.
        guard let domainName,
              defaults.persistentDomain(forName: domainName)?[systemLanguagesKey] == nil,
              let picked = defaults.string(forKey: defaultsKey).flatMap(AppLanguage.init(rawValue:)),
              picked != .system
        else {
            return
        }
        picked.store(in: defaults)
    }

    /// The localization out of `localizations` the app would start in with
    /// the languages macOS reads from `defaults` now: the one picked in
    /// Settings, one System Settings set for the app, or the Mac's.
    static func launchLocalization(
        defaults: UserDefaults = .standard,
        localizations: [String] = Bundle.main.localizations
    ) -> String? {
        Bundle.preferredLocalizations(
            from: localizations,
            forPreferences: defaults.stringArray(forKey: systemLanguagesKey)
        ).first
    }

    /// The locale numbers and dates in the app's own text are written in:
    /// the language the app runs in, whatever the Mac's region, so they
    /// read as the words around them do.
    static var formattingLocale: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    }
}
