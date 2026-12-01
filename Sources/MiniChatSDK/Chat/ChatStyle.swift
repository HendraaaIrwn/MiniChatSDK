import UIKit

enum ChatStyle {
    static let canvas = color(light: 0xFFFFFF, dark: 0x171717)
    static let outgoingSurface = color(light: 0xF0F0F0, dark: 0x303030)
    static let incomingSurface = color(light: 0xFAFAFA, dark: 0x202020)
    static let incomingBorder = color(light: 0xE7E7E7, dark: 0x383838)
    static let textPrimary = color(light: 0x171717, dark: 0xF5F5F5)
    static let textSecondary = color(light: 0x666666, dark: 0xB0B0B0)

    static let composerSurface = color(light: 0xFFFFFF, dark: 0x212121)
    static let composerBorder = color(light: 0xDADADA, dark: 0x494949)
    static let placeholder = color(light: 0x707070, dark: 0xA3A3A3)
    static let actionFill = color(light: 0x171717, dark: 0xFFFFFF)
    static let actionGlyph = color(light: 0xFFFFFF, dark: 0x171717)
    static let disabledFill = color(light: 0xE8E8E8, dark: 0x414141)
    static let disabledGlyph = color(light: 0x858585, dark: 0x969696)
    static let successText = color(light: 0x166534, dark: 0x86EFAC)
    static let warningText = color(light: 0x92400E, dark: 0xFCD34D)
    static let errorText = color(light: 0xB91C1C, dark: 0xFCA5A5)

    static func borderColor(_ color: UIColor, for traits: UITraitCollection) -> CGColor {
        if #available(iOS 13.0, *) {
            return color.resolvedColor(with: traits).cgColor
        }
        return color.cgColor
    }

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
