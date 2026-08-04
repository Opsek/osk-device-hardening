import SwiftUI

/// 4-pt spacing scale. Use named tokens rather than raw numbers so the rhythm
/// stays consistent across screens.
public enum OpsekSpacing {
    public static let xxs: CGFloat = 2
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
    public static let xxxl: CGFloat = 48

    /// Corner radii.
    ///
    /// `small`/`medium`/`large` are the legacy scale kept for existing call
    /// sites. The explicit tokens below mirror the design handoff 1:1
    /// (cards 12, modals 16, inputs 9, rows 8, pills 999, banners 10,
    /// ticks 2) — prefer them in new code.
    public enum Radius {
        public static let small: CGFloat = 6
        public static let medium: CGFloat = 10
        public static let large: CGFloat = 16

        /// Cards and panels (handoff: 12).
        public static let card: CGFloat = 12
        /// Modal sheets (handoff: 16).
        public static let modal: CGFloat = 16
        /// Text inputs and selects (handoff: 9).
        public static let input: CGFloat = 9
        /// List rows (handoff: 8).
        public static let row: CGFloat = 8
        /// Buttons and pills (handoff: capsule 999).
        public static let pill: CGFloat = 999
        /// Inline banners, fact rows, log panels (handoff: 10).
        public static let banner: CGFloat = 10
        /// Segmented tick strips (handoff: 2).
        public static let tick: CGFloat = 2
    }
}
