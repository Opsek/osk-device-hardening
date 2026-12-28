import SwiftUI
import DesignSystem

/// Prototype-style in-window modal: everything in the content pane blurs and
/// dims behind a centered card. Replaces `.sheet` where the design calls for
/// the modal to float over the page rather than slide from the title bar.
///
/// A page only declares its modals. `opsekModalHost()` draws them, so the
/// banner and the introduction above the page dim along with it.
///
/// No tap-to-dismiss on the scrim: every modal carries an explicit Cancel
/// or Done, and destructive flows must not be dismissable by a stray click.
public extension View {
    func opsekModal<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        @ViewBuilder content: (Item) -> Content
    ) -> some View {
        declareModal(item.wrappedValue.map { AnyView(content($0).id($0.id)) })
    }

    func opsekModal<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        declareModal(isPresented.wrappedValue ? AnyView(content()) : nil)
    }

    /// Apply once, around everything that must dim behind a modal.
    func opsekModalHost() -> some View {
        modifier(ModalHost())
    }

    private func declareModal(_ modal: AnyView?) -> some View {
        transformPreference(ModalKey.self) { $0 = modal ?? $0 }
    }
}

private struct ModalKey: PreferenceKey {
    static var defaultValue: AnyView? { nil }
    static func reduce(value: inout AnyView?, nextValue: () -> AnyView?) {
        value = value ?? nextValue()
    }
}

/// Content height of the modal card, measured so the scroll view can hug
/// small cards instead of greedily filling the window (ScrollView always
/// takes the full proposed height in its scroll axis).
private struct ModalContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct ModalHost: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isActive = false

    /// Handoff opkModal. Reduce Motion keeps the same timing on the
    /// opacity-only transition.
    private let timing = Animation.timingCurve(0.22, 0.9, 0.28, 1, duration: 0.3)

    func body(content: Content) -> some View {
        content
            .blur(radius: isActive ? 3 : 0)
            .allowsHitTesting(!isActive)
            .accessibilityHidden(isActive)
            .animation(timing, value: isActive)
            .overlayPreferenceValue(ModalKey.self) { modal in
                ZStack {
                    if let modal {
                        OpsekColors.scrim.opacity(0.42)
                            .ignoresSafeArea()
                            .transition(.opacity)
                        ModalCard(modal: modal)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .scale(scale: 0.985)).combined(with: .offset(y: 14))
                            )
                    }
                }
                .animation(timing, value: modal != nil)
                .onChange(of: modal != nil) { isActive = $0 }
            }
    }
}

private struct ModalCard: View {
    let modal: AnyView

    @Environment(\.opsekUIScale) private var uiScale
    @Environment(\.colorScheme) private var colorScheme
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            // Handoff max-height calc(100% - 40px), overflow-y auto:
            // taller content scrolls inside the card.
            let heightCap = max(proxy.size.height - 40, 0)
            // Reserve space outside the fixed-width card for a visible scroll bar.
            let gutter = NSScroller.scrollerWidth(for: .small, scrollerStyle: .legacy)
            ScrollView(.vertical) {
                modal
                    .padding(.trailing, contentHeight > heightCap ? gutter : 0)
                    .opsekScrollIndicators()
                    .background(
                        GeometryReader { inner in
                            Color.clear
                                .preference(key: ModalContentHeightKey.self, value: inner.size.height)
                        }
                    )
            }
            .frame(height: min(contentHeight, heightCap))
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.modal, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
            )
            .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.modal, style: .continuous))
            .shadow(color: modalShadowColor, radius: 35, y: 24)
            .padding(OpsekSpacing.xl)
            .frame(width: proxy.size.width, height: proxy.size.height)
            // The host lives in the content pane, right of the rail.
            // Shifting by half the rail width centers the card on the
            // window, like the full-window overlay of the prototype.
            .offset(x: -OpsekChrome.railWidth * uiScale / 2)
            .onPreferenceChange(ModalContentHeightKey.self) { contentHeight = $0 }
        }
        .accessibilityAddTraits(.isModal)
    }

    /// Handoff `--shadow-modal`: 0 24px 70px -20px, ink at 55% in light,
    /// black at 75% in dark. SwiftUI has no spread, so the shadow drops the
    /// -20px spread and uses radius 35, half the 70px blur.
    private var modalShadowColor: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.75)
            : Color(.sRGB, red: 32 / 255, green: 39 / 255, blue: 40 / 255, opacity: 0.55)
    }
}
