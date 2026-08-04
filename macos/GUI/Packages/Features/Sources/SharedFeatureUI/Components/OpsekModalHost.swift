import SwiftUI
import DesignSystem

/// Prototype-style in-window modal: the page content blurs and dims behind
/// a centered card. Replaces `.sheet` where the design calls for the modal
/// to float over the page rather than slide from the title bar.
///
/// No tap-to-dismiss on the scrim: every modal carries an explicit Cancel
/// or Done, and destructive flows must not be dismissable by a stray click.
///
/// Handoff: scrim rgba(24,30,31,.42) over a 3px-blurred page, card on
/// `surfaceElevated` with a 16px radius and the `--shadow-modal` drop
/// shadow (0 24px 70px -20px), entering over .3s cubic-bezier(.22,.9,.28,1)
/// with opacity + translateY(14px) + scale(.985). The card caps at the
/// window height minus 40px and scrolls internally past that.
public extension View {
    @ViewBuilder
    func opsekModal<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(OpsekModalModifier(isActive: item.wrappedValue != nil) {
            if let value = item.wrappedValue {
                content(value)
            }
        })
    }

    @ViewBuilder
    func opsekModal<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(OpsekModalModifier(isActive: isPresented.wrappedValue) {
            if isPresented.wrappedValue {
                content()
            }
        })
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

private struct OpsekModalModifier<Modal: View>: ViewModifier {
    let isActive: Bool
    @ViewBuilder let modal: () -> Modal

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.opsekUIScale) private var uiScale
    @Environment(\.colorScheme) private var colorScheme
    @State private var contentHeight: CGFloat = 0

    func body(content: Content) -> some View {
        ZStack {
            content
                .blur(radius: isActive ? 3 : 0)
                .allowsHitTesting(!isActive)
                .accessibilityHidden(isActive)

            if isActive {
                OpsekColors.scrim.opacity(0.42)
                    .ignoresSafeArea()
                    .transition(.opacity)

                GeometryReader { proxy in
                    // Handoff max-height calc(100% - 40px), overflow-y auto:
                    // taller content scrolls inside the card.
                    let heightCap = max(proxy.size.height - 40, 0)
                    ScrollView(.vertical) {
                        modal()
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
                    // The host lives in the content pane, right of the rail;
                    // shifting by half the rail centers the card on the
                    // window itself, like the prototype's full-window overlay.
                    .offset(x: -OpsekChrome.railWidth * uiScale / 2)
                    .onPreferenceChange(ModalContentHeightKey.self) { contentHeight = $0 }
                }
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(with: .scale(scale: 0.985)).combined(with: .offset(y: 14))
                )
                .accessibilityAddTraits(.isModal)
            }
        }
        // Handoff opkModal: .3s cubic-bezier(.22,.9,.28,1). Reduce Motion
        // keeps the same timing on the opacity-only transition.
        .animation(.timingCurve(0.22, 0.9, 0.28, 1, duration: 0.3), value: isActive)
    }

    /// Handoff `--shadow-modal`: 0 24px 70px -20px, ink at 55% in light,
    /// black at 75% in dark. SwiftUI has no spread, so radius 35 stands in
    /// for blur 70 - 2x20 spread.
    private var modalShadowColor: Color {
        colorScheme == .dark
            ? Color.black.opacity(0.75)
            : Color(.sRGB, red: 32 / 255, green: 39 / 255, blue: 40 / 255, opacity: 0.55)
    }
}
