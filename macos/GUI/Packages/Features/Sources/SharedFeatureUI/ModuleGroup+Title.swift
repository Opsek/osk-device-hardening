import Domain
import Foundation
import Localization

public extension ModuleGroup {
    var title: LocalizedStringResource {
        switch self {
        case .system: return L.Dashboard.Category.system
        case .security: return L.Dashboard.Category.security
        case .network: return L.Dashboard.Category.network
        case .privacy: return L.Dashboard.Category.privacy
        }
    }
}
