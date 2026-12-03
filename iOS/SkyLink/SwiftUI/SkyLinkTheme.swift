import SwiftUI

/// Skylink's original palette is intentionally independent of system appearance.
enum SkyLinkTheme {
    static let blue = Color(uiColor: SkyLinkAssets.Colors.Themes.primary ?? .systemBlue)
    static let ink = Color(red: 0.12, green: 0.16, blue: 0.21)
    static let muted = Color(red: 0.43, green: 0.47, blue: 0.52)
    static let purple = Color(uiColor: SkyLinkAssets.Colors.purpleColor ?? .systemPurple)
    static func font(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Sora-SemiBold" : "Sora-Regular", size: size, relativeTo: .body)
    }
}
