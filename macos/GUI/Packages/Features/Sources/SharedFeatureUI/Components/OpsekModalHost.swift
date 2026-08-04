import SwiftUI
import DesignSystem

/// Prototype-style in-window modal: the page content blurs and dims behind
/// a centered card. Replaces `.sheet` where the design calls for the modal
/// to float over the page rather than slide from the title bar.
///
/// No tap-to-dismiss on the scrim: every modal carries an explicit Cancel
/// or Done, and destructive flows must not be dismissable by a stray click.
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

private struct OpsekModalModifier<Modal: View>: ViewModifier {
    let isActive: Bool
    @ViewBuilder let modal: () -> Modal

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.opsekUIScale) private var uiScale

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

                modal()
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous))
                    .shadow(color: OpsekColors.scrim.opacity(0.45), radius: 40, y: 18)
                    .padding(OpsekSpacing.xl)
                    // The host lives in the content pane, right of the rail;
                    // shifting by half the rail centers the card on the
                    // window itself, like the prototype's full-window overlay.
                    .offset(x: -OpsekChrome.railWidth * uiScale / 2)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.985)).combined(with: .offset(y: 12))
                    )
                    .accessibilityAddTraits(.isModal)
            }
        }
        .animation(.easeOut(duration: 0.25), value: isActive)
    }
}
