import Foundation
import SwiftUI

/// Type-safe access to every localized string the app uses. New strings
/// must be added both here AND in `Resources/Localizable.xcstrings`, and
/// the relationship is checked at test time.
///
/// Architectural rule: **no UI module is allowed to construct a raw
/// `String(localized:)` or `LocalizedStringResource("...")` directly**.
/// All localized strings flow through `L.*`. Lint via `git grep`:
///   git grep -nE 'LocalizedStringResource\("'   <- should match only this file
public enum L {
    public enum Common {
        public static let cancel = LocalizedStringResource("common.cancel", bundle: .atURL(Bundle.module.bundleURL))
        public static let close = LocalizedStringResource("common.close", bundle: .atURL(Bundle.module.bundleURL))
        public static let dontAskAgain = LocalizedStringResource("common.dontAskAgain", bundle: .atURL(Bundle.module.bundleURL))
        public static let openSystemSettings = LocalizedStringResource("common.openSystemSettings", bundle: .atURL(Bundle.module.bundleURL))
        public static let comingSoon = LocalizedStringResource("common.comingSoon", bundle: .atURL(Bundle.module.bundleURL))
        public static let yes = LocalizedStringResource("common.yes", bundle: .atURL(Bundle.module.bundleURL))
        public static let no = LocalizedStringResource("common.no", bundle: .atURL(Bundle.module.bundleURL))
    }

    public enum App {
        public static let title = LocalizedStringResource("app.title", bundle: .atURL(Bundle.module.bundleURL))
    }

    public enum Settings {
        public static let title = LocalizedStringResource("settings.title", bundle: .atURL(Bundle.module.bundleURL))

        public enum Tabs {
            public static let general = LocalizedStringResource("settings.tabs.general", bundle: .atURL(Bundle.module.bundleURL))
            public static let behavior = LocalizedStringResource("settings.tabs.behavior", bundle: .atURL(Bundle.module.bundleURL))
            public static let logsBackups = LocalizedStringResource("settings.tabs.logsBackups", bundle: .atURL(Bundle.module.bundleURL))
            public static let privacy = LocalizedStringResource("settings.tabs.privacy", bundle: .atURL(Bundle.module.bundleURL))
            public static let advanced = LocalizedStringResource("settings.tabs.advanced", bundle: .atURL(Bundle.module.bundleURL))
            public static let about = LocalizedStringResource("settings.tabs.about", bundle: .atURL(Bundle.module.bundleURL))
        }

        public enum General {
            public static let language = LocalizedStringResource("settings.general.language", bundle: .atURL(Bundle.module.bundleURL))
            public static let theme = LocalizedStringResource("settings.general.theme", bundle: .atURL(Bundle.module.bundleURL))

            public enum ThemeOption {
                public static let system = LocalizedStringResource("settings.general.theme.system", bundle: .atURL(Bundle.module.bundleURL))
                public static let light = LocalizedStringResource("settings.general.theme.light", bundle: .atURL(Bundle.module.bundleURL))
                public static let dark = LocalizedStringResource("settings.general.theme.dark", bundle: .atURL(Bundle.module.bundleURL))
            }
            public static let showInMenuBar = LocalizedStringResource("settings.general.showInMenuBar", bundle: .atURL(Bundle.module.bundleURL))
        }

        public enum Behavior {
            public enum Backup {
                public static let section = LocalizedStringResource("settings.behavior.section.backup", bundle: .atURL(Bundle.module.bundleURL))
                public static let askToggle = LocalizedStringResource("settings.behavior.backup.askToggle", bundle: .atURL(Bundle.module.bundleURL))
                public static let askToggleHelp = LocalizedStringResource("settings.behavior.backup.askToggle.help", bundle: .atURL(Bundle.module.bundleURL))
                public static let defaultBehavior = LocalizedStringResource("settings.behavior.backup.defaultBehavior", bundle: .atURL(Bundle.module.bundleURL))
                public static let defaultCreate = LocalizedStringResource("settings.behavior.backup.defaultBehavior.create", bundle: .atURL(Bundle.module.bundleURL))
                public static let defaultSkip = LocalizedStringResource("settings.behavior.backup.defaultBehavior.skip", bundle: .atURL(Bundle.module.bundleURL))
                public static let reset = LocalizedStringResource("settings.behavior.backup.reset", bundle: .atURL(Bundle.module.bundleURL))
            }
            public enum Apply {
                public static let section = LocalizedStringResource("settings.behavior.section.apply", bundle: .atURL(Bundle.module.bundleURL))
                public static let dryRunToggle = LocalizedStringResource("settings.behavior.apply.dryRunToggle", bundle: .atURL(Bundle.module.bundleURL))
                public static let confirmParanoid = LocalizedStringResource("settings.behavior.apply.confirmParanoid", bundle: .atURL(Bundle.module.bundleURL))
            }
        }

        public enum Placeholder {
            public static let title = LocalizedStringResource("settings.tab.placeholder.title", bundle: .atURL(Bundle.module.bundleURL))
            public static let body = LocalizedStringResource("settings.tab.placeholder.body", bundle: .atURL(Bundle.module.bundleURL))
        }

        public enum PersistError {
            public static let title = LocalizedStringResource("settings.persistError.title", bundle: .atURL(Bundle.module.bundleURL))
        }
    }

    public enum Permissions {
        public static let adminRequired = LocalizedStringResource("permissions.adminRequired.title", bundle: .atURL(Bundle.module.bundleURL))
        public static let fullDiskAccessRequired = LocalizedStringResource("permissions.fullDiskAccessRequired.title", bundle: .atURL(Bundle.module.bundleURL))
        public static let scriptTreeMissing = LocalizedStringResource("permissions.scriptTreeMissing.title", bundle: .atURL(Bundle.module.bundleURL))
    }

    public enum Root {
        public enum Sidebar {
            public static let dashboard = LocalizedStringResource("root.sidebar.dashboard", bundle: .atURL(Bundle.module.bundleURL))
            public static let modules = LocalizedStringResource("root.sidebar.modules", bundle: .atURL(Bundle.module.bundleURL))
            public static let snapshots = LocalizedStringResource("root.sidebar.snapshots", bundle: .atURL(Bundle.module.bundleURL))
            public static let mdm = LocalizedStringResource("root.sidebar.mdm", bundle: .atURL(Bundle.module.bundleURL))
            public static let settings = LocalizedStringResource("root.sidebar.settings", bundle: .atURL(Bundle.module.bundleURL))
        }
        public enum Placeholder {
            public static let title = LocalizedStringResource("root.placeholder.title", bundle: .atURL(Bundle.module.bundleURL))
            public static let body = LocalizedStringResource("root.placeholder.body", bundle: .atURL(Bundle.module.bundleURL))
        }
    }
}

/// Lists every raw key referenced by `L`. Used by tests to verify the
/// String Catalog stays in sync with code without scraping the source tree.
public enum LocalizedKeyRegistry {
    public static let allKeys: [String] = [
        "common.cancel",
        "common.close",
        "common.dontAskAgain",
        "common.openSystemSettings",
        "common.comingSoon",
        "common.yes",
        "common.no",
        "app.title",
        "settings.title",
        "settings.tabs.general",
        "settings.tabs.behavior",
        "settings.tabs.logsBackups",
        "settings.tabs.privacy",
        "settings.tabs.advanced",
        "settings.tabs.about",
        "settings.general.language",
        "settings.general.theme",
        "settings.general.theme.system",
        "settings.general.theme.light",
        "settings.general.theme.dark",
        "settings.general.showInMenuBar",
        "settings.behavior.section.backup",
        "settings.behavior.backup.askToggle",
        "settings.behavior.backup.askToggle.help",
        "settings.behavior.backup.defaultBehavior",
        "settings.behavior.backup.defaultBehavior.create",
        "settings.behavior.backup.defaultBehavior.skip",
        "settings.behavior.backup.reset",
        "settings.behavior.section.apply",
        "settings.behavior.apply.dryRunToggle",
        "settings.behavior.apply.confirmParanoid",
        "settings.tab.placeholder.title",
        "settings.tab.placeholder.body",
        "settings.persistError.title",
        "permissions.adminRequired.title",
        "permissions.fullDiskAccessRequired.title",
        "permissions.scriptTreeMissing.title",
        "root.sidebar.dashboard",
        "root.sidebar.modules",
        "root.sidebar.snapshots",
        "root.sidebar.mdm",
        "root.sidebar.settings",
        "root.placeholder.title",
        "root.placeholder.body"
    ]
}
