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
    /// `small`, `medium` and `large` are the legacy scale. The role tokens
    /// below mirror the design handoff 1:1. Use them in new code.
    public enum Radius {
        public static let small: CGFloat = 6
        public static let medium: CGFloat = 10
        public static let large: CGFloat = 16

        /// Cards and panels.
        public static let card: CGFloat = 12
        /// Modal sheets.
        public static let modal: CGFloat = 16
        /// Text inputs and selects.
        public static let input: CGFloat = 9
        /// List rows.
        public static let row: CGFloat = 8
        /// Buttons and pills, drawn as a capsule.
        public static let pill: CGFloat = 999
        /// Inline banners, fact rows, log panels.
        public static let banner: CGFloat = 10
        /// Segmented tick strips.
        public static let tick: CGFloat = 2
    }
}
