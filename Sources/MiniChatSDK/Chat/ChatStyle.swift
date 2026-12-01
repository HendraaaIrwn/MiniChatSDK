import UIKit

enum ChatStyle {
    static let canvas = color(light: 0xFFFFFF, dark: 0x171717)
    static let outgoingSurface = color(light: 0xF0F0F0, dark: 0x303030)
    static let incomingSurface = color(light: 0xFAFAFA, dark: 0x202020)
    static let incomingBorder = color(light: 0xE7E7E7, dark: 0x383838)
    static let textPrimary = color(light: 0x171717, dark: 0xF5F5F5)
    static let textSecondary = color(light: 0x666666, dark: 0xB0B0B0)

    private static func color(light: UInt32, dark: UInt32) -> UIColor {
        if #available(iOS 13.0, *) {
            return UIColor { traits in
                rgb(traits.userInterfaceStyle == .dark ? dark : light)
            }
        }
        return rgb(light)
    }

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
