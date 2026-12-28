import AppKit
import SwiftUI
import Domain
import Localization

/// The primary action and copy action always use the same GitHub page.
public struct VersionButton: View {
    private let reference: BuildReference
    private let open: (URL) -> Bool
    private let write: (String) -> Bool

    @Environment(\.opsekUIScale) private var uiScale
    @State private var hovering = false
    @FocusState private var copyFocused: Bool
    @State private var feedback: LocalizedStringResource?
    @State private var attempt = 0

    public init(reference: BuildReference) {
        self.init(reference: reference, open: { NSWorkspace.shared.open($0) },
                  write: { Self.copy($0, to: .general) })
    }

    init(reference: BuildReference, open: @escaping (URL) -> Bool, write: @escaping (String) -> Bool) {
        self.reference = reference
        self.open = open
        self.write = write
    }

    static func copy(_ text: String, to board: NSPasteboard) -> Bool {
        let item = NSPasteboardItem()
        guard item.setString(text, forType: .string) else { return false }
        board.clearContents()
        return board.writeObjects([item])
    }

    private var openLabel: LocalizedStringResource {
        switch reference.destination {
        case .release: return L.Root.openRelease(reference.version)
        case .commit(let hash): return L.Root.openBuild(hash)
        case .releases: return L.Root.openReleases
        }
    }

    private var copyIcon: String {
        guard let feedback else { return "doc.on.doc" }
        return feedback.key == L.Root.linkCopied.key ? "checkmark" : "exclamationmark.triangle"
    }

    public var body: some View {
        let showCopy = hovering || copyFocused || feedback != nil
        let shape = RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input, style: .continuous)
        HStack(spacing: 0) {
            Button {
                feedback = open(reference.pageURL) ? nil : L.Root.openFailed
                attempt += 1
            } label: {
                HStack(spacing: 8 * uiScale) {
                    Image(systemName: "tag")
                        .opsekFont(.iconMedium)
                        .foregroundStyle(OpsekColors.accent)
                    VStack(alignment: .leading, spacing: 3 * uiScale) {
                        HStack(spacing: 4 * uiScale) {
                            ViewThatFits(in: .horizontal) {
                                Text(feedback ?? L.Root.version(reference.version))
                                if let feedback {
                                    Text(feedback).minimumScaleFactor(0.8)
                                } else {
                                    Text(verbatim: "v" + reference.version).minimumScaleFactor(0.85)
                                }
                            }
                            .opsekFont(.labelSmall)
                            .foregroundStyle(OpsekColors.textOnChrome)
                            Image(systemName: "arrow.up.right")
                                .opsekFont(.iconXSmall)
                                .foregroundStyle(OpsekColors.textOnChromeMuted)
                        }
                        if case let .commit(hash) = reference.destination {
                            Text(verbatim: String(hash.prefix(12)))
                                .opsekFont(.monoSmall)
                                .foregroundStyle(OpsekColors.textOnChromeMuted)
                        }
                    }
                    .lineLimit(1)
                }
                .padding(.leading, 10 * uiScale)
                .padding(.vertical, 9 * uiScale)
                .frame(maxWidth: .infinity, minHeight: 40 * uiScale, alignment: .leading)
                .contentShape(Rectangle())
            }
            .help(Text(openLabel))
            .accessibilityLabel(Text(openLabel))

            Button {
                feedback = write(reference.pageURL.absoluteString) ? L.Root.linkCopied : L.Root.copyFailed
                attempt += 1
            } label: {
                Image(systemName: copyIcon)
                    .opsekFont(.iconSmall)
                    .foregroundStyle(OpsekColors.textOnChromeSecondary)
                    .opacity(showCopy ? 1 : 0)
                    .frame(width: 34 * uiScale, height: 40 * uiScale)
                    .overlay(alignment: .leading) {
                        if showCopy {
                            Rectangle().fill(OpsekColors.chromeHairline)
                                .frame(width: 1, height: 18 * uiScale)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .focused($copyFocused)
            .help(Text(L.Root.copyLink))
            .accessibilityLabel(Text(L.Root.copyLink))
            .accessibilityValue(Text(feedback.map { String(localized: $0) } ?? ""))
        }
        .buttonStyle(.plain)
        .background(shape.fill(OpsekColors.chromeHairline.opacity(hovering ? 1 : 0.5)))
        .overlay(shape.strokeBorder(OpsekColors.chromeHairline).allowsHitTesting(false))
        .onHover { hovering = $0 }
        .task(id: attempt) {
            guard feedback != nil else { return }
            do { try await Task.sleep(nanoseconds: 2_000_000_000) }
            catch { return }
            feedback = nil
        }
    }
}
