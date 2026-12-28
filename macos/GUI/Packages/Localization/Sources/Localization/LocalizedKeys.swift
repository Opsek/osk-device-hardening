import Foundation
import SwiftUI

/// Type-safe access to every localized string the app uses. Add each new
/// string both here and in `Resources/Localizable.xcstrings`. Tests check
/// that the two match.
///
/// Architectural rule: **no UI module is allowed to construct a raw
/// `String(localized:)` or `LocalizedStringResource("...")` directly**.
/// All localized strings go through `L.*`. To check, run the command
/// below. It matches only this file:
///   git grep -nE 'LocalizedStringResource\("'
public enum L {
    private static let bundle = Bundle.module.bundleURL

    private static func r(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .atURL(bundle))
    }

    private static func r(
        _ key: StaticString,
        defaultValue: String.LocalizationValue
    ) -> LocalizedStringResource {
        LocalizedStringResource(
            key,
            defaultValue: defaultValue,
            bundle: .atURL(bundle)
        )
    }

    public enum Failure {
        public static let purge = r("failure.purge")
        public static let restore = r("failure.restore")
        public static let restoreScript = r("failure.restoreScript")
        public static let name = r("failure.name")
        public static let folderAccess = r("failure.folderAccess")
        public static let folderMissing = r("failure.folderMissing")
        public static let profileMissing = r("failure.profileMissing")
        public static let profile = r("failure.profile")
        public static let blocked = r("failure.blocked")
        public static let audit = r("failure.audit")
        public static let cancelled = r("failure.cancelled")
        public static let exit = r("failure.exit")
        public static let launch = r("failure.launch")
        public static let scriptMissing = r("failure.scriptMissing")
        public static let noRelease = r("failure.noRelease")
        public static let updateDecoding = r("failure.updateDecoding")
        public static let updateNetwork = r("failure.updateNetwork")
    }

    public enum Common {
        public static let cancel = r("common.cancel")
        public static let close = r("common.close")
        public static let done = r("common.done")
        public static let dontAskAgain = r("common.dontAskAgain")
        public static let openSystemSettings = r("common.openSystemSettings")
        public static let yes = r("common.yes")
        public static let no = r("common.no")
        public static let showTechnicalLog = r("common.showTechnicalLog")
        public static let expanded = r("common.expanded")
        public static let collapsed = r("common.collapsed")
        public static let failedSteps = r("common.failedSteps")
    }

    public enum App {
        public static let title = r("app.title")
    }

    public enum Dashboard {
        public static let scoreTitle = r("dashboard.scoreTitle")
        public static let runAgain = r("dashboard.runAgain")
        public static let notScanned = r("dashboard.notScanned")
        public static let runScan = r("dashboard.runScan")
        public static let startingChecks = r("dashboard.startingChecks")
        public static let runningA11y = r("dashboard.runningA11y")
        public static let scoreSuffix = r("dashboard.scoreSuffix")
        public static let scannedAt = r("dashboard.scannedAt")
        public static let passedChip = r("dashboard.passedChip")
        public static let toFixChip = r("dashboard.toFixChip")
        public static let outOfDate = r("dashboard.outOfDate")
        public static let checksCaption = r("dashboard.checksCaption")
        public static let scoreOutOf = r("dashboard.scoreOutOf")
        public static let noScoreYet = r("dashboard.noScoreYet")
        public static let tableCheck = r("dashboard.tableCheck")
        public static let tableLocation = r("dashboard.tableLocation")
        public static let tableCategory = r("dashboard.tableCategory")
        public static let tableImportance = r("dashboard.tableImportance")
        public static let resultsAfterScan = r("dashboard.resultsAfterScan")
        public static let scanInProgress = r("dashboard.scanInProgress")
        public static let footerRun = r("dashboard.footerRun")
        public static let allPassed = r("dashboard.allPassed")
        public static let fixFindings = r("dashboard.fixFindings")
        public static let fixOneFinding = r("dashboard.fixOneFinding")
        public static let fixNFindings = r("dashboard.fixNFindings")
        public static let showHowToFix = r("dashboard.showHowToFix")
        public static let expandsRemediation = r("dashboard.expandsRemediation")
        public static let appleInstructions = r("dashboard.appleInstructions")
        public static let requiresRestart = r("dashboard.requiresRestart")
        public static let passedWord = r("dashboard.passedWord")
        public static let categoryA11y = r("dashboard.categoryA11y")
        public static let categoryA11ySimple = r("dashboard.categoryA11ySimple")

        public enum Pill {
            public static let pass = r("dashboard.pill.pass")
            public static let fail = r("dashboard.pill.fail")
            public static let critical = r("dashboard.pill.critical")
            public static let high = r("dashboard.pill.high")
            public static let medium = r("dashboard.pill.medium")
            public static let low = r("dashboard.pill.low")
        }

        public enum Chip {
            public static let scanning = r("dashboard.chip.scanning")
            public static let queued = r("dashboard.chip.queued")
            public static let ok = r("dashboard.chip.ok")
            public static let oneIssue = r("dashboard.chip.oneIssue")
            public static let issues = r("dashboard.chip.issues")
            public static let noChecks = r("dashboard.chip.noChecks")
            public static let notRun = r("dashboard.chip.notRun")
        }

        public enum Category {
            public static let general = r("dashboard.category.general")
            public static let system = r("dashboard.category.system")
            public static let security = r("dashboard.category.security")
            public static let network = r("dashboard.category.network")
            public static let privacy = r("dashboard.category.privacy")
        }
    }

    public enum Settings {
        public static let title = r("settings.title")

        public enum Tabs {
            public static let general = r("settings.tabs.general")
            public static let behavior = r("settings.tabs.behavior")
            public static let updates = r("settings.tabs.updates")
            public static let about = r("settings.tabs.about")
        }

        public enum General {
            public static let language = r("settings.general.language")
            public static let theme = r("settings.general.theme")

            public enum ThemeOption {
                public static let system = r("settings.general.theme.system")
                public static let light = r("settings.general.theme.light")
                public static let dark = r("settings.general.theme.dark")
            }
            public static let showInMenuBar = r("settings.general.showInMenuBar")
        }

        public enum Updates {
            public static let productName = r("settings.updates.productName")
            public static let check = r("settings.updates.check")
            public static let checking = r("settings.updates.checking")
            public static let downloadVerify = r("settings.updates.downloadVerify")
            public static let verifying = r("settings.updates.verifying")

            public static func version(version: String, build: String) -> LocalizedStringResource {
                r("settings.updates.version", defaultValue: "Version \(version) (\(build))")
            }

            public static func versionOpenParen(version: String) -> LocalizedStringResource {
                r("settings.updates.versionOpenParen", defaultValue: "Version \(version) (")
            }

            public static let versionCloseParen = r("settings.updates.versionCloseParen")

            public static func openCommit(_ build: String) -> LocalizedStringResource {
                r("settings.updates.openCommit", defaultValue: "Open commit \(build) on GitHub")
            }

            public static func newVersion(_ version: String) -> LocalizedStringResource {
                r("settings.updates.newVersion", defaultValue: "New version \(version) available.")
            }

            public static func current(_ version: String) -> LocalizedStringResource {
                r("settings.updates.current", defaultValue: "Your version is current (\(version)).")
            }

            public static func verifiedSaved(_ path: String) -> LocalizedStringResource {
                r("settings.updates.verifiedSaved", defaultValue: "Verified installer saved to \(path).")
            }

            public static let notConfigured = r("settings.updates.notConfigured")
            public static let unsigned = r("settings.updates.unsigned")
            public static let badSignature = r("settings.updates.badSignature")
            public static let assetNotListed = r("settings.updates.assetNotListed")
            public static let checksumMismatch = r("settings.updates.checksumMismatch")

            public static func downloadFailed(_ message: String) -> LocalizedStringResource {
                r("settings.updates.downloadFailed", defaultValue: "Could not download the update: \(message)")
            }
        }

        public enum About {
            public static let audits = r("settings.about.audits")
            public static let privacy = r("settings.about.privacy")
            public static let github = r("settings.about.github")
            public static let help = r("settings.about.help")

            public static func openLink(_ title: String) -> LocalizedStringResource {
                r("settings.about.openLink", defaultValue: "Open \(title)")
            }
        }

        public enum WeProtect {
            public static let title = r("settings.weProtect.title")
            public static let body = r("settings.weProtect.body")
            public static let cta = r("settings.weProtect.cta")
        }

        public enum Behavior {
            public enum Backup {
                public static let section = r("settings.behavior.section.backup")
                public static let askToggle = r("settings.behavior.backup.askToggle")
                public static let askToggleHelp = r("settings.behavior.backup.askToggle.help")
                public static let defaultBehavior = r("settings.behavior.backup.defaultBehavior")
                public static let defaultCreate = r("settings.behavior.backup.defaultBehavior.create")
                public static let defaultSkip = r("settings.behavior.backup.defaultBehavior.skip")
                public static let reset = r("settings.behavior.backup.reset")
            }
            public enum Apply {
                public static let section = r("settings.behavior.section.apply")
                public static let dryRunToggle = r("settings.behavior.apply.dryRunToggle")
                public static let confirmParanoid = r("settings.behavior.apply.confirmParanoid")
            }
        }

        public enum PersistError {
            public static let title = r("settings.persistError.title")
            public static let a11yHint = r("settings.persistError.a11yHint")
        }
    }

    public enum Permissions {
        public static let scriptStep = r("permissions.scriptStep")
        public static let adminRequired = r("permissions.adminRequired.title")
        public static let fullDiskAccessRequired = r("permissions.fullDiskAccessRequired.title")
        public static let scriptTreeMissing = r("permissions.scriptTreeMissing.title")
    }

    public enum Root {
        public enum Sidebar {
            public static let dashboard = r("root.sidebar.dashboard")
            public static let modules = r("root.sidebar.modules")
            public static let snapshots = r("root.sidebar.snapshots")
            public static let mdm = r("root.sidebar.mdm")
            public static let settings = r("root.sidebar.settings")
        }
        public static let deviceHardening = r("root.deviceHardening")
        public static let openOpsek = r("root.openOpsek")
        public static let visitOpsek = r("root.visitOpsek")
        public static let review = r("root.review")
        public static let permissionNeedsAttention = r("root.permissions.one")
        public static func permissionsNeedAttention(_ count: Int) -> LocalizedStringResource {
            r("root.permissions.other", defaultValue: "\(count) permissions need attention")
        }
        public static func openCommit(_ build: String) -> LocalizedStringResource {
            r("root.openCommit", defaultValue: "Open commit \(build) on GitHub")
        }
    }

    public enum MenuBar {
        public static let accessibilityDescription = r("menubar.a11y")
        public static let rerunAudit = r("menubar.rerun")
        public static let openApp = r("menubar.open")
        public static let quit = r("menubar.quit")
        public static let scoreUnknown = r("menubar.scoreUnknown")
        public static func lastAudit(_ date: String) -> LocalizedStringResource {
            r("menubar.lastAudit", defaultValue: "Last audit: \(date)")
        }
        public static func score(_ value: Int) -> LocalizedStringResource {
            r("menubar.score", defaultValue: "Security score: \(value) / 100")
        }
    }

    public enum Snapshots {
        public enum Stat {
            public static let lastSaved = r("snapshots.stat.lastSaved")
            public static let restorePoints = r("snapshots.stat.restorePoints")
            public static let onDiskUsage = r("snapshots.stat.onDiskUsage")
            public static let now = r("snapshots.stat.now")
            public static let minAgo = r("snapshots.stat.minAgo")
            public static let hAgo = r("snapshots.stat.hAgo")
            public static let dAgo = r("snapshots.stat.dAgo")
        }

        public static let create = r("snapshots.create")
        public static let creating = r("snapshots.creating")
        public static let createHelp = r("snapshots.create.help")
        public static let purgeAll = r("snapshots.purgeAll")
        public static let purgeAllHelp = r("snapshots.purgeAll.help")
        public static let empty = r("snapshots.empty")
        public static let currentState = r("snapshots.currentState")
        public static let behindOne = r("snapshots.behind.one")
        public static func behindOther(_ count: Int) -> LocalizedStringResource {
            r("snapshots.behind.other", defaultValue: "now · \(count) restore points behind it")
        }
        public static let restoring = r("snapshots.restoring")
        public static let restore = r("snapshots.restore")
        public static let showInFinder = r("snapshots.showInFinder")
        public static let deleteHelp = r("snapshots.delete.help")
        public static let noRollback = r("snapshots.noRollback")
        public static let noRollbackHelp = r("snapshots.noRollback.help")
        public static let changesOne = r("snapshots.changes.one")
        public static func changesOther(_ count: Int) -> LocalizedStringResource {
            r("snapshots.changes.other", defaultValue: "\(count) changes")
        }

        public enum Kind {
            public static let manual = r("snapshots.kind.manual")
            public static let beforeRecommended = r("snapshots.kind.beforeRecommended")
            public static let beforeStrict = r("snapshots.kind.beforeStrict")
            public static let beforeCustom = r("snapshots.kind.beforeCustom")
        }

        public enum Delete {
            public static let title = r("snapshots.delete.title")
            public static let message = r("snapshots.delete.message")
            public static let action = r("snapshots.delete.action")
            public static func a11y(_ name: String) -> LocalizedStringResource {
                r("snapshots.delete.a11y", defaultValue: "Delete \(name)")
            }
        }

        public enum Purge {
            public static let title = r("snapshots.purge.title")
            public static let messageOne = r("snapshots.purge.message.one")
            public static func messageOther(_ count: Int) -> LocalizedStringResource {
                r(
                    "snapshots.purge.message.other",
                    defaultValue: "This deletes all \(count) restore points and their rollback scripts permanently. You cannot undo this."
                )
            }
            public static let action = r("snapshots.purge.action")
        }

        public enum RestoreConfirm {
            public static let title = r("snapshots.restoreConfirm.title")
            public static let message = r("snapshots.restoreConfirm.message")
            public static let hint = r("snapshots.restoreConfirm.hint")
        }

        public enum Info {
            public static let title = r("snapshots.info.title")
            public static let body1 = r("snapshots.info.body.1")
            public static let body2 = r("snapshots.info.body.2")
            public static let body3 = r("snapshots.info.body.3")
            public static let body4 = r("snapshots.info.body.4")
            public static let body5 = r("snapshots.info.body.5")
            public static let body6 = r("snapshots.info.body.6")
            public static let body7 = r("snapshots.info.body.7")
            public static let bullet1a = r("snapshots.info.bullet1.a")
            public static let bullet1b = r("snapshots.info.bullet1.b")
            public static let bullet1c = r("snapshots.info.bullet1.c")
            public static let bullet2a = r("snapshots.info.bullet2.a")
            public static let bullet2b = r("snapshots.info.bullet2.b")
            public static let bullet2c = r("snapshots.info.bullet2.c")
            public static let bullet2d = r("snapshots.info.bullet2.d")
            public static let bullet3a = r("snapshots.info.bullet3.a")
            public static let bullet3b = r("snapshots.info.bullet3.b")
            public static let bullet4a = r("snapshots.info.bullet4.a")
            public static let bullet4b = r("snapshots.info.bullet4.b")
            public static let folderA11y = r("snapshots.info.folder.a11y")
            public static let done = r("snapshots.info.done")
        }

        public static func affectedPath(_ path: String) -> LocalizedStringResource {
            r("snapshots.affectedPath.a11y", defaultValue: "Affected path: \(path)")
        }

        public enum VM {
            public static let cannotRestore = r("snapshots.vm.cannotRestore")
            public static let restoreFailed = r("snapshots.vm.restoreFailed")
            public static let restorePartial = r("snapshots.vm.restorePartial")
            public static let restoreUnconfirmed = r("snapshots.vm.restoreUnconfirmed")
            public static func restoreSuccess(_ name: String) -> LocalizedStringResource {
                r(
                    "snapshots.vm.restoreSuccess",
                    defaultValue: "The system returned to the state in \(name). Run the scan again to update your score."
                )
            }
            public static let resultSuccess = r("snapshots.vm.result.success")
            public static let resultWarning = r("snapshots.vm.result.warning")
            public static let resultFailure = r("snapshots.vm.result.failure")
            public static let factRestorePoint = r("snapshots.vm.fact.restorePoint")
            public static let factScript = r("snapshots.vm.fact.script")
            public static let purgeEmpty = r("snapshots.vm.purgeEmpty")
            public static let purgeDeleted = r("snapshots.vm.purgeDeleted")
            public static func deleted(_ name: String) -> LocalizedStringResource {
                r("snapshots.vm.deleted", defaultValue: "Restore point \(name) deleted.")
            }
            public static func savedAt(_ path: String) -> LocalizedStringResource {
                r("snapshots.vm.savedAt", defaultValue: "Restore point saved at \(path).")
            }
            public static let createCancelled = r("snapshots.vm.createCancelled")
        }
    }

    public enum MDM {
        public static let basedOnStrict = r("mdm.basedOnStrict")
        public static let basedOnRecommended = r("mdm.basedOnRecommended")
        public static let safariDetail = r("mdm.safariDetail")
        public static let remoteDetail = r("mdm.remoteDetail")
        public static let bluetoothDetail = r("mdm.bluetoothDetail")
        public static let privacyDetail = r("mdm.privacyDetail")
        public static let sharingDetail = r("mdm.sharingDetail")
        public static let sharingTitle = r("mdm.sharingTitle")
        public static let dnsDetail = r("mdm.dnsDetail")
        public static let strictGuestDetail = r("mdm.strictGuestDetail")
        public static let guestDetail = r("mdm.guestDetail")
        public static let guestTitle = r("mdm.guestTitle")
        public static let updatesDetail = r("mdm.updatesDetail")
        public static let gatekeeperDetail = r("mdm.gatekeeperDetail")
        public static let firewallDetail = r("mdm.firewallDetail")
        public static let fileVaultDetail = r("mdm.fileVaultDetail")
        public static let strictLockDetail = r("mdm.strictLockDetail")
        public static let lockDetail = r("mdm.lockDetail")
        public static let strictPasswordDetail = r("mdm.strictPasswordDetail")
        public static let passwordDetail = r("mdm.passwordDetail")
        public static let recommended = r("mdm.preset.recommended")
        public static let strict = r("mdm.preset.strict")
        public static let custom = r("mdm.preset.custom")
        public static func payloadsCount(_ count: Int) -> LocalizedStringResource {
            r("mdm.payloadsCount", defaultValue: "\(count) payloads")
        }
        public static let payloadsSelected = r("mdm.payloadsSelected")
        public static let generate = r("mdm.generate")
        public static let generating = r("mdm.generating")
        public static let customA11yInactive = r("mdm.custom.a11y.inactive")
        public static func customA11yActive(_ count: Int) -> LocalizedStringResource {
            r(
                "mdm.custom.a11y.active",
                defaultValue: "Custom, \(count) payloads. Toggle payloads below to build a custom set."
            )
        }
        public static let profileReady = r("mdm.result.ready")
        public static let openInSystemSettings = r("mdm.result.openSettings")
        public static let showInFinder = r("mdm.result.showFinder")
        public static let installHint = r("mdm.result.installHint")
        public static func errorA11y(_ message: String) -> LocalizedStringResource {
            r("mdm.error.a11y", defaultValue: "Error: \(message)")
        }
        public static let whatEnforces = r("mdm.manifest.title")
        public static let addToSelection = r("mdm.payload.add")
        public static let removeFromSelection = r("mdm.payload.remove")
        public static let selected = r("mdm.payload.selected")
        public static let notSelected = r("mdm.payload.notSelected")
        public static let strictOnlyA11y = r("mdm.payload.strictOnly")
        public static let strictChip = r("mdm.chip.strict")

        public enum Explainer {
            public enum Step1 {
                public static let title = r("mdm.explainer.01.title")
                public static let copy = r("mdm.explainer.01.copy")
            }
            public enum Step2 {
                public static let title = r("mdm.explainer.02.title")
                public static let copy = r("mdm.explainer.02.copy")
            }
            public enum Step3 {
                public static let title = r("mdm.explainer.03.title")
                public static let copy = r("mdm.explainer.03.copy")
            }
        }

        public enum Payload {
            public static let passwordPolicy = r("mdm.payload.passwordPolicy")
            public static let screenLock = r("mdm.payload.screenLock")
            public static let fileVault = r("mdm.payload.fileVault")
            public static let firewall = r("mdm.payload.firewall")
            public static let gatekeeper = r("mdm.payload.gatekeeper")
            public static let updates = r("mdm.payload.updates")
            public static let guestAutoLogin = r("mdm.payload.guestAutoLogin")
            public static let dns = r("mdm.payload.dns")
            public static let airdrop = r("mdm.payload.airdrop")
            public static let diagnostics = r("mdm.payload.diagnostics")
            public static let bluetooth = r("mdm.payload.bluetooth")
            public static let screenSharing = r("mdm.payload.screenSharing")
            public static let safari = r("mdm.payload.safari")
        }
    }

    public enum Modules {
        public static func name(id: String, fallback: String) -> String {
            Bundle.module.localizedString(forKey: "modules.item.\(id).name", value: fallback, table: nil)
        }

        public static func summary(id: String, fallback: String) -> String {
            Bundle.module.localizedString(forKey: "modules.item.\(id).summary", value: fallback, table: nil)
        }

        public static let apply = r("modules.apply")
        public static let clear = r("modules.clear")
        public static let applyNow = r("modules.applyNow")
        public static let selectedKicker = r("modules.selectedKicker")

        public enum Preset {
            public static let recommended = r("modules.preset.recommended")
            public static let strict = r("modules.preset.strict")
            public static let custom = r("modules.preset.custom")

            public static func customA11y(count: Int) -> LocalizedStringResource {
                r(
                    "modules.preset.customA11y",
                    defaultValue: "Custom, \(count) modules. Toggle modules below to build a custom set."
                )
            }
        }

        public enum Tag {
            public static let applied = r("modules.tag.applied")
            public static let recommended = r("modules.tag.recommended")
            public static let strictOnly = r("modules.tag.strictOnly")
        }

        public enum Row {
            public static let helpAlreadyApplied = r("modules.row.help.alreadyApplied")
            public static let helpRemove = r("modules.row.help.remove")
            public static let helpAdd = r("modules.row.help.add")
            public static let a11ySelected = r("modules.row.a11y.selected")
            public static let a11yNotSelected = r("modules.row.a11y.notSelected")
            public static let a11yAppliedSuffix = r("modules.row.a11y.appliedSuffix")
        }

        public static func groupSelected(selected: Int, total: Int) -> LocalizedStringResource {
            r("modules.group.selected", defaultValue: "\(selected) / \(total) selected")
        }

        public enum StrictGate {
            public static let title = r("modules.strictGate.title")
            public static func body(count: Int) -> LocalizedStringResource {
                r(
                    "modules.strictGate.body",
                    defaultValue: "Strict Mode applies all \(count) modules. It turns off AirDrop, Bluetooth and Wi-Fi. Some workflows will stop."
                )
            }
            public static let typePrompt = r("modules.strictGate.typePrompt")
            public static let placeholder = r("modules.strictGate.placeholder")
            public static let typeHint = r("modules.strictGate.typeHint")
            public static let a11yLabel = r("modules.strictGate.a11yLabel")
        }

        public enum Banner {
            public static func appliedOne(time: String) -> LocalizedStringResource {
                r("modules.banner.applied.one", defaultValue: "1 module applied at \(time).")
            }
            public static func appliedOther(count: Int, time: String) -> LocalizedStringResource {
                r("modules.banner.applied.other", defaultValue: "\(count) modules applied at \(time).")
            }
            public static func restorePoint(_ path: String) -> LocalizedStringResource {
                r("modules.banner.restorePoint", defaultValue: "Restore point: \(path)")
            }
            public static let noRestorePoint = r("modules.banner.noRestorePoint")
            public static let restoreHelp = r("modules.banner.restoreHelp")
        }

        public static func progressSteps(percent: Int, done: Int, total: Int) -> LocalizedStringResource {
            r("modules.progressSteps", defaultValue: "\(percent)%  (\(done) of \(total) steps)")
        }

        public enum Run {
            public static let previewingRecommended = r("modules.run.previewingRecommended")
            public static let previewingStrict = r("modules.run.previewingStrict")
            public static let previewingCustom = r("modules.run.previewingCustom")
            public static let applyingRecommended = r("modules.run.applyingRecommended")
            public static let applyingStrict = r("modules.run.applyingStrict")
            public static let applyingCustom = r("modules.run.applyingCustom")
        }

        public enum Confirm {
            public static let recommended = r("modules.confirm.recommended")
            public static let strict = r("modules.confirm.strict")
            public static func customOne() -> LocalizedStringResource {
                r("modules.confirm.custom.one", defaultValue: "Apply 1 selected module")
            }
            public static func customOther(count: Int) -> LocalizedStringResource {
                r("modules.confirm.custom.other", defaultValue: "Apply \(count) selected modules")
            }
        }

        public enum Summary {
            public static func recommendedOne() -> LocalizedStringResource {
                r("modules.summary.recommended.one", defaultValue: "Recommended profile · 1 module")
            }
            public static func recommendedOther(count: Int) -> LocalizedStringResource {
                r("modules.summary.recommended.other", defaultValue: "Recommended profile · \(count) modules")
            }
            public static func strictOne() -> LocalizedStringResource {
                r("modules.summary.strict.one", defaultValue: "Strict Mode · 1 module")
            }
            public static func strictOther(count: Int) -> LocalizedStringResource {
                r("modules.summary.strict.other", defaultValue: "Strict Mode · \(count) modules")
            }
            public static func customOne() -> LocalizedStringResource {
                r("modules.summary.custom.one", defaultValue: "Custom selection · 1 module")
            }
            public static func customOther(count: Int) -> LocalizedStringResource {
                r("modules.summary.custom.other", defaultValue: "Custom selection · \(count) modules")
            }
        }

        public enum Name {
            public static let recommendedProfile = r("modules.name.recommendedProfile")
            public static let recommendedShort = r("modules.name.recommendedShort")
            public static let strictMode = r("modules.name.strictMode")
            public static let selectedModules = r("modules.name.selectedModules")
            public static func selectedModulesCount(_ count: Int) -> LocalizedStringResource {
                r("modules.name.selectedModulesCount", defaultValue: "\(count) selected modules")
            }
            public static func selectedModuleOne() -> LocalizedStringResource {
                r("modules.name.selectedModule.one", defaultValue: "1 selected module")
            }
        }

        public enum Error {
            public static let unconfirmed = r("modules.error.unconfirmed")
            public static let selectionChanged = r("modules.error.selectionChanged")
            public static let cancelled = r("modules.error.cancelled")
        }

        public enum Result {
            public static let attention = r("modules.result.attention")
            public static let manualLock = r("modules.result.manualLock")
            public static let manualVault = r("modules.result.manualVault")
            public static let previewFailed = r("modules.result.previewFailed")
            public static let previewTitle = r("modules.result.previewTitle")
            public static let warningTitle = r("modules.result.warningTitle")
            public static let completeTitle = r("modules.result.completeTitle")

            public static func previewMessageOne(name: String) -> LocalizedStringResource {
                r(
                    "modules.result.previewMessage.one",
                    defaultValue: "The preview examined 1 module from \(name). It made no changes. If it looks right, apply it now."
                )
            }
            public static func previewMessageOther(count: Int, name: String) -> LocalizedStringResource {
                r(
                    "modules.result.previewMessage.other",
                    defaultValue: "The preview examined \(count) modules from \(name). It made no changes. If it looks right, apply it now."
                )
            }
            public static func warningMessageOne() -> LocalizedStringResource {
                r(
                    "modules.result.warningMessage.one",
                    defaultValue: "1 module applied, but some steps could not be completed. Run the scan again to update your score."
                )
            }
            public static func warningMessageOther(count: Int) -> LocalizedStringResource {
                r(
                    "modules.result.warningMessage.other",
                    defaultValue: "\(count) modules applied, but some steps could not be completed. Run the scan again to update your score."
                )
            }
            public static func completeMessageOne() -> LocalizedStringResource {
                r(
                    "modules.result.completeMessage.one",
                    defaultValue: "1 module applied. Run the scan again to update your score."
                )
            }
            public static func completeMessageOther(count: Int) -> LocalizedStringResource {
                r(
                    "modules.result.completeMessage.other",
                    defaultValue: "\(count) modules applied. Run the scan again to update your score."
                )
            }
        }

        public enum Fact {
            public static let restoreUnconfirmed = r("modules.fact.restore.unconfirmed")
            public static let profile = r("modules.fact.profile")
            public static let modules = r("modules.fact.modules")
            public static let restorePoint = r("modules.fact.restorePoint")
            public static let restoreSavedWithRealApply = r("modules.fact.restore.savedWithRealApply")
            public static let restoreSkipped = r("modules.fact.restore.skipped")
        }
    }
}

/// Lists every raw key referenced by `L`. Used by tests to verify the
/// String Catalog stays in sync with code without scraping the source tree.
public enum LocalizedKeyRegistry {
    public static let allKeys: [String] = [
        "common.cancel",
        "common.close",
        "common.done",
        "common.dontAskAgain",
        "common.openSystemSettings",
        "common.yes",
        "common.no",
        "common.showTechnicalLog",
        "common.expanded",
        "common.collapsed",
        "common.failedSteps",
        "app.title",
        "dashboard.scoreTitle",
        "dashboard.runAgain",
        "dashboard.notScanned",
        "dashboard.runScan",
        "dashboard.startingChecks",
        "dashboard.runningA11y",
        "dashboard.scoreSuffix",
        "dashboard.scannedAt",
        "dashboard.passedChip",
        "dashboard.toFixChip",
        "dashboard.outOfDate",
        "dashboard.checksCaption",
        "dashboard.scoreOutOf",
        "dashboard.noScoreYet",
        "dashboard.tableCheck",
        "dashboard.tableLocation",
        "dashboard.tableCategory",
        "dashboard.tableImportance",
        "dashboard.resultsAfterScan",
        "dashboard.scanInProgress",
        "dashboard.footerRun",
        "dashboard.allPassed",
        "dashboard.fixFindings",
        "dashboard.fixOneFinding",
        "dashboard.fixNFindings",
        "dashboard.showHowToFix",
        "dashboard.expandsRemediation",
        "dashboard.appleInstructions",
        "dashboard.requiresRestart",
        "dashboard.passedWord",
        "dashboard.categoryA11y",
        "dashboard.categoryA11ySimple",
        "dashboard.pill.pass",
        "dashboard.pill.fail",
        "dashboard.pill.critical",
        "dashboard.pill.high",
        "dashboard.pill.medium",
        "dashboard.pill.low",
        "dashboard.chip.scanning",
        "dashboard.chip.queued",
        "dashboard.chip.ok",
        "dashboard.chip.oneIssue",
        "dashboard.chip.issues",
        "dashboard.chip.noChecks",
        "dashboard.chip.notRun",
        "dashboard.category.general",
        "dashboard.category.system",
        "dashboard.category.security",
        "dashboard.category.network",
        "dashboard.category.privacy",
        "settings.title",
        "settings.tabs.general",
        "settings.tabs.behavior",
        "settings.tabs.updates",
        "settings.tabs.about",
        "settings.general.language",
        "settings.general.theme",
        "settings.general.theme.system",
        "settings.general.theme.light",
        "settings.general.theme.dark",
        "settings.general.showInMenuBar",
        "settings.updates.productName",
        "settings.updates.check",
        "settings.updates.checking",
        "settings.updates.downloadVerify",
        "settings.updates.verifying",
        "settings.updates.version",
        "settings.updates.versionOpenParen",
        "settings.updates.versionCloseParen",
        "settings.updates.openCommit",
        "settings.updates.newVersion",
        "settings.updates.current",
        "settings.updates.verifiedSaved",
        "settings.updates.notConfigured",
        "settings.updates.unsigned",
        "settings.updates.badSignature",
        "settings.updates.assetNotListed",
        "settings.updates.checksumMismatch",
        "settings.updates.downloadFailed",
        "settings.about.audits",
        "settings.about.privacy",
        "settings.about.github",
        "settings.about.help",
        "settings.about.openLink",
        "settings.weProtect.title",
        "settings.weProtect.body",
        "settings.weProtect.cta",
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
        "settings.persistError.title",
        "settings.persistError.a11yHint",
        "permissions.adminRequired.title",
        "permissions.fullDiskAccessRequired.title",
        "permissions.scriptTreeMissing.title",
        "root.sidebar.dashboard",
        "root.sidebar.modules",
        "root.sidebar.snapshots",
        "root.sidebar.mdm",
        "root.sidebar.settings",
        "root.deviceHardening",
        "root.openOpsek",
        "root.visitOpsek",
        "root.review",
        "root.permissions.one",
        "root.permissions.other",
        "root.openCommit",
        "menubar.a11y",
        "menubar.rerun",
        "menubar.open",
        "menubar.quit",
        "menubar.scoreUnknown",
        "menubar.lastAudit",
        "menubar.score",
        "snapshots.stat.lastSaved",
        "snapshots.stat.restorePoints",
        "snapshots.stat.onDiskUsage",
        "snapshots.stat.now",
        "snapshots.stat.minAgo",
        "snapshots.stat.hAgo",
        "snapshots.stat.dAgo",
        "snapshots.create",
        "snapshots.creating",
        "snapshots.create.help",
        "snapshots.purgeAll",
        "snapshots.purgeAll.help",
        "snapshots.empty",
        "snapshots.currentState",
        "snapshots.behind.one",
        "snapshots.behind.other",
        "snapshots.restoring",
        "snapshots.restore",
        "snapshots.showInFinder",
        "snapshots.delete.help",
        "snapshots.noRollback",
        "snapshots.noRollback.help",
        "snapshots.changes.one",
        "snapshots.changes.other",
        "snapshots.kind.manual",
        "snapshots.kind.beforeRecommended",
        "snapshots.kind.beforeStrict",
        "snapshots.kind.beforeCustom",
        "snapshots.delete.title",
        "snapshots.delete.message",
        "snapshots.delete.action",
        "snapshots.delete.a11y",
        "snapshots.purge.title",
        "snapshots.purge.message.one",
        "snapshots.purge.message.other",
        "snapshots.purge.action",
        "snapshots.restoreConfirm.title",
        "snapshots.restoreConfirm.message",
        "snapshots.restoreConfirm.hint",
        "snapshots.info.title",
        "snapshots.info.body.1",
        "snapshots.info.body.2",
        "snapshots.info.body.3",
        "snapshots.info.body.4",
        "snapshots.info.body.5",
        "snapshots.info.body.6",
        "snapshots.info.body.7",
        "snapshots.info.bullet1.a",
        "snapshots.info.bullet1.b",
        "snapshots.info.bullet1.c",
        "snapshots.info.bullet2.a",
        "snapshots.info.bullet2.b",
        "snapshots.info.bullet2.c",
        "snapshots.info.bullet2.d",
        "snapshots.info.bullet3.a",
        "snapshots.info.bullet3.b",
        "snapshots.info.bullet4.a",
        "snapshots.info.bullet4.b",
        "snapshots.info.folder.a11y",
        "snapshots.info.done",
        "snapshots.affectedPath.a11y",
        "snapshots.vm.cannotRestore",
        "snapshots.vm.restoreFailed",
        "snapshots.vm.restorePartial",
        "snapshots.vm.restoreUnconfirmed",
        "snapshots.vm.restoreSuccess",
        "snapshots.vm.result.success",
        "snapshots.vm.result.warning",
        "snapshots.vm.result.failure",
        "snapshots.vm.fact.restorePoint",
        "snapshots.vm.fact.script",
        "snapshots.vm.purgeEmpty",
        "snapshots.vm.purgeDeleted",
        "snapshots.vm.deleted",
        "snapshots.vm.savedAt",
        "snapshots.vm.createCancelled",
        "mdm.preset.recommended",
        "mdm.preset.strict",
        "mdm.preset.custom",
        "mdm.payloadsCount",
        "mdm.payloadsSelected",
        "mdm.generate",
        "mdm.generating",
        "mdm.custom.a11y.inactive",
        "mdm.custom.a11y.active",
        "mdm.result.ready",
        "mdm.result.openSettings",
        "mdm.result.showFinder",
        "mdm.result.installHint",
        "mdm.error.a11y",
        "mdm.manifest.title",
        "mdm.payload.add",
        "mdm.payload.remove",
        "mdm.payload.selected",
        "mdm.payload.notSelected",
        "mdm.payload.strictOnly",
        "mdm.chip.strict",
        "mdm.explainer.01.title",
        "mdm.explainer.01.copy",
        "mdm.explainer.02.title",
        "mdm.explainer.02.copy",
        "mdm.explainer.03.title",
        "mdm.explainer.03.copy",
        "mdm.payload.passwordPolicy",
        "mdm.payload.screenLock",
        "mdm.payload.fileVault",
        "mdm.payload.firewall",
        "mdm.payload.gatekeeper",
        "mdm.payload.updates",
        "mdm.payload.guestAutoLogin",
        "mdm.payload.dns",
        "mdm.payload.airdrop",
        "mdm.payload.diagnostics",
        "mdm.payload.bluetooth",
        "mdm.payload.screenSharing",
        "mdm.payload.safari",
        "modules.apply",
        "modules.clear",
        "modules.applyNow",
        "modules.selectedKicker",
        "modules.preset.recommended",
        "modules.preset.strict",
        "modules.preset.custom",
        "modules.preset.customA11y",
        "modules.tag.applied",
        "modules.tag.recommended",
        "modules.tag.strictOnly",
        "modules.row.help.alreadyApplied",
        "modules.row.help.remove",
        "modules.row.help.add",
        "modules.row.a11y.selected",
        "modules.row.a11y.notSelected",
        "modules.row.a11y.appliedSuffix",
        "modules.group.selected",
        "modules.strictGate.title",
        "modules.strictGate.body",
        "modules.strictGate.typePrompt",
        "modules.strictGate.placeholder",
        "modules.strictGate.typeHint",
        "modules.strictGate.a11yLabel",
        "modules.banner.applied.one",
        "modules.banner.applied.other",
        "modules.banner.restorePoint",
        "modules.banner.noRestorePoint",
        "modules.banner.restoreHelp",
        "modules.progressSteps",
        "modules.run.previewingRecommended",
        "modules.run.previewingStrict",
        "modules.run.previewingCustom",
        "modules.run.applyingRecommended",
        "modules.run.applyingStrict",
        "modules.run.applyingCustom",
        "modules.confirm.recommended",
        "modules.confirm.strict",
        "modules.confirm.custom.one",
        "modules.confirm.custom.other",
        "modules.summary.recommended.one",
        "modules.summary.recommended.other",
        "modules.summary.strict.one",
        "modules.summary.strict.other",
        "modules.summary.custom.one",
        "modules.summary.custom.other",
        "modules.name.recommendedProfile",
        "modules.name.recommendedShort",
        "modules.name.strictMode",
        "modules.name.selectedModules",
        "modules.name.selectedModulesCount",
        "modules.name.selectedModule.one",
        "modules.error.cancelled",
        "modules.result.previewTitle",
        "modules.result.warningTitle",
        "modules.result.completeTitle",
        "modules.result.previewMessage.one",
        "modules.result.previewMessage.other",
        "modules.result.warningMessage.one",
        "modules.result.warningMessage.other",
        "modules.result.completeMessage.one",
        "modules.result.completeMessage.other",
        "modules.fact.profile",
        "modules.fact.modules",
        "modules.fact.restorePoint",
        "modules.fact.restore.savedWithRealApply",
        "modules.error.selectionChanged",
        "modules.result.previewFailed",
        "modules.error.unconfirmed",
        "modules.result.manualVault",
        "modules.result.manualLock",
        "modules.result.attention",
        "modules.fact.restore.unconfirmed",
        "permissions.scriptStep",
        "mdm.passwordDetail",
        "mdm.strictPasswordDetail",
        "mdm.lockDetail",
        "mdm.strictLockDetail",
        "mdm.fileVaultDetail",
        "mdm.firewallDetail",
        "mdm.gatekeeperDetail",
        "mdm.updatesDetail",
        "mdm.guestTitle",
        "mdm.guestDetail",
        "mdm.strictGuestDetail",
        "mdm.dnsDetail",
        "mdm.sharingTitle",
        "mdm.sharingDetail",
        "mdm.privacyDetail",
        "mdm.bluetoothDetail",
        "mdm.remoteDetail",
        "mdm.safariDetail",
        "mdm.basedOnRecommended",
        "mdm.basedOnStrict",
        "failure.updateNetwork",
        "failure.updateDecoding",
        "failure.noRelease",
        "failure.scriptMissing",
        "failure.launch",
        "failure.exit",
        "failure.cancelled",
        "failure.audit",
        "failure.blocked",
        "failure.profile",
        "failure.profileMissing",
        "failure.folderMissing",
        "failure.folderAccess",
        "failure.name",
        "failure.restoreScript",
        "failure.restore",
        "failure.purge",
        "modules.fact.restore.skipped"
    ]
}
