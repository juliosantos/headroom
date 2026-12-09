import AppKit
import SwiftUI

enum HeadroomPalette {
    static func adaptive(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(rgb >> 16) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255,
                alpha: 1
            )
        }
    }

    static let green = Color(nsColor: adaptive(light: 0x09552E, dark: 0x52E699))
    static let blue = Color(nsColor: adaptive(light: 0x12467C, dark: 0x8CC7FF))
    static let red = Color(nsColor: adaptive(light: 0x89251E, dark: 0xFF8278))
    static let amber = Color(nsColor: adaptive(light: 0x704400, dark: 0xFFB84C))
    static let cyan = Color(nsColor: adaptive(light: 0x075667, dark: 0x5CEBF9))
    static let coral = Color(nsColor: adaptive(light: 0x893C24, dark: 0xF57B5C))
    static let purple = Color(nsColor: adaptive(light: 0x5D3589, dark: 0xB88CFA))
    static let caption = Color(nsColor: adaptive(light: 0x45484D, dark: 0xBFC2C7))
}
