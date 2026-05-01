import SwiftUI

// Clever Cloud brand colors — ported verbatim from the iOS CCColors so the
// shared LiquidBackgroundView animation looks identical on macOS.
// Reference: https://www.clever-cloud.com/style-guide/

extension Color {

    // MARK: - Base
    static let cleverPrimary       = Color(hex: "#a51050")
    static let cleverPurple        = Color(hex: "#3a3871")
    static let cleverCherry        = Color(hex: "#a51050")
    static let cleverOrange        = Color(hex: "#f57461")
    static let cleverRed1          = Color(hex: "#e63f48")
    static let cleverRed2          = Color(hex: "#de233c")
    static let cleverRed3          = Color(hex: "#cb1c42")

    // MARK: - Neutral
    static let cleverNeutralGrey       = Color(hex: "#73738e")
    static let cleverNeutralWhite      = Color(hex: "#fff")
    static let cleverNeutralBlack      = Color(hex: "#13172e")
    static let cleverNeutralGreyLight  = Color(hex: "#f9f9fb")
    static let cleverNeutralPurpleGrey = Color(hex: "#deddee")

    // MARK: - Tint
    static let cleverTintBlack = Color(hex: "#1c2045")
    static let cleverTintWhite = Color(hex: "#f1f0fb")

    // MARK: - Blur
    static let cleverBlurPurple = Color(hex: "#5754aa")

    // MARK: - Product
    static let cleverProductGreen      = Color(hex: "#11bea9")
    static let cleverProductOrange     = Color(hex: "#f57461")
    static let cleverProductPurple     = Color(hex: "#4e4ed9")
    static let cleverProductGreenApple = Color(hex: "#11aa20")

    nonisolated init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

extension LinearGradient {
    // linear-gradient(90deg, #f57461, #cb1c42, #a51050)
    @MainActor static let cleverLinearRed = LinearGradient(
        colors: [.cleverOrange, .cleverRed3, .cleverPrimary],
        startPoint: .leading,
        endPoint: .trailing
    )

    // linear-gradient(90deg, #a51050, #cb1c42, #f57461)
    @MainActor static let cleverLinearOrange = LinearGradient(
        colors: [.cleverPrimary, .cleverRed3, .cleverOrange],
        startPoint: .leading,
        endPoint: .trailing
    )
}
