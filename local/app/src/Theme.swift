import SwiftUI
import AppKit

enum Theme {
    static func hex(_ value: UInt32) -> NSColor { NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1) }
    static func adaptive(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? hex(dark) : hex(light) })
    }
    static let text = adaptive(0xE9EDF5,0x1C2536)
    static let background = adaptive(0x0D131D, 0xF1F4F9)
    static let sidebar = adaptive(0x111A27, 0xE8EDF5)
    static let card = adaptive(0x151F2D, 0xFFFFFF)
    static let elevated = adaptive(0x19293B, 0xF8FAFD)
    static let border = adaptive(0x2A3A50, 0xCDD5E2)
    static let blue = adaptive(0x82B0FF,0x245EC0)
    static let success = adaptive(0x54D68C,0x17633A)
    static let warning = adaptive(0xF5B267,0x904800)
    static let danger = adaptive(0xFF7B86,0xA51C30)
    static let muted = adaptive(0xA3B0C2,0x526174)
    static let purple = Color(nsColor: hex(0x8264FF))
    static let shared = Brand.shared
}
