import SwiftUI
import ScreenGradeCore

enum PresetVisuals {
    static func symbolName(for preset: ColorPreset) -> String {
        switch preset {
        case .neutral: "circle"
        case .naturalPunch: "sun.max.fill"
        case .soft: "cloud.fill"
        case .dim: "moon.fill"
        case .deepDim: "moon.zzz.fill"
        case .brightenDarkVideo: "lightbulb.fill"
        case .washedOutFix: "drop.degreesign.fill"
        case .deepBlacks: "circle.bottomhalf.filled"
        case .cinemaNeutral: "film"
        case .warmPrint: "flame.fill"
        case .coolPrint: "snowflake"
        case .matte: "rectangle.dashed"
        case .densePrint: "square.fill.on.square.fill"
        case .mono: "circle.lefthalf.filled"
        case .noir: "theatermasks.fill"
        case .silverScreen: "sparkles.rectangle.stack"
        case .paperPrint: "doc.richtext"
        }
    }

    static func symbolName(for category: PresetCategory) -> String {
        switch category {
        case .essentials: "slider.horizontal.3"
        case .correction: "wand.and.stars"
        case .cinema: "film"
        case .mono: "circle.lefthalf.filled"
        }
    }

    /// Shadow → highlight character of each grade, used by the tone strip.
    static func toneStops(for preset: ColorPreset) -> [Color] {
        switch preset {
        case .neutral:
            stops(0.08, 0.28, 0.50, 0.72, 0.92)
        case .naturalPunch:
            [
                rgb(0.05, 0.05, 0.06),
                rgb(0.22, 0.20, 0.18),
                rgb(0.52, 0.48, 0.42),
                rgb(0.82, 0.78, 0.70),
                rgb(0.98, 0.96, 0.92)
            ]
        case .soft:
            [
                rgb(0.14, 0.14, 0.15),
                rgb(0.34, 0.33, 0.32),
                rgb(0.54, 0.53, 0.51),
                rgb(0.72, 0.71, 0.68),
                rgb(0.88, 0.87, 0.84)
            ]
        case .dim:
            stops(0.05, 0.18, 0.34, 0.50, 0.70)
        case .deepDim:
            stops(0.03, 0.10, 0.20, 0.32, 0.46)
        case .brightenDarkVideo:
            [
                rgb(0.12, 0.12, 0.14),
                rgb(0.32, 0.32, 0.34),
                rgb(0.55, 0.54, 0.52),
                rgb(0.76, 0.74, 0.70),
                rgb(0.94, 0.92, 0.88)
            ]
        case .washedOutFix:
            [
                rgb(0.03, 0.03, 0.04),
                rgb(0.18, 0.17, 0.16),
                rgb(0.42, 0.40, 0.36),
                rgb(0.70, 0.66, 0.58),
                rgb(0.96, 0.94, 0.88)
            ]
        case .deepBlacks:
            [
                rgb(0.01, 0.01, 0.02),
                rgb(0.10, 0.10, 0.11),
                rgb(0.34, 0.32, 0.30),
                rgb(0.68, 0.64, 0.58),
                rgb(0.95, 0.93, 0.88)
            ]
        case .cinemaNeutral:
            [
                rgb(0.04, 0.04, 0.05),
                rgb(0.18, 0.17, 0.16),
                rgb(0.42, 0.40, 0.37),
                rgb(0.70, 0.67, 0.60),
                rgb(0.94, 0.92, 0.86)
            ]
        case .warmPrint:
            [
                rgb(0.06, 0.04, 0.03),
                rgb(0.28, 0.18, 0.12),
                rgb(0.58, 0.42, 0.28),
                rgb(0.86, 0.72, 0.52),
                rgb(0.98, 0.92, 0.78)
            ]
        case .coolPrint:
            [
                rgb(0.03, 0.04, 0.07),
                rgb(0.12, 0.16, 0.24),
                rgb(0.32, 0.40, 0.52),
                rgb(0.58, 0.68, 0.80),
                rgb(0.86, 0.92, 0.98)
            ]
        case .matte:
            [
                rgb(0.12, 0.12, 0.13),
                rgb(0.30, 0.29, 0.28),
                rgb(0.48, 0.46, 0.43),
                rgb(0.66, 0.63, 0.58),
                rgb(0.82, 0.80, 0.74)
            ]
        case .densePrint:
            [
                rgb(0.03, 0.03, 0.03),
                rgb(0.14, 0.13, 0.11),
                rgb(0.34, 0.30, 0.24),
                rgb(0.62, 0.54, 0.42),
                rgb(0.90, 0.84, 0.72)
            ]
        case .mono:
            stops(0.05, 0.22, 0.45, 0.70, 0.92)
        case .noir:
            stops(0.00, 0.08, 0.30, 0.72, 0.98)
        case .silverScreen:
            [
                rgb(0.10, 0.11, 0.13),
                rgb(0.28, 0.30, 0.34),
                rgb(0.48, 0.52, 0.58),
                rgb(0.70, 0.74, 0.80),
                rgb(0.90, 0.93, 0.97)
            ]
        case .paperPrint:
            [
                rgb(0.14, 0.10, 0.07),
                rgb(0.34, 0.26, 0.18),
                rgb(0.58, 0.46, 0.32),
                rgb(0.80, 0.68, 0.48),
                rgb(0.94, 0.86, 0.70)
            ]
        }
    }

    static func accent(for preset: ColorPreset) -> Color {
        switch preset {
        case .neutral: Color(white: 0.72)
        case .naturalPunch: Color(red: 0.95, green: 0.78, blue: 0.42)
        case .soft: Color(red: 0.78, green: 0.80, blue: 0.86)
        case .dim, .deepDim: Color(red: 0.55, green: 0.58, blue: 0.72)
        case .brightenDarkVideo: Color(red: 0.98, green: 0.86, blue: 0.45)
        case .washedOutFix: Color(red: 0.86, green: 0.62, blue: 0.38)
        case .deepBlacks: Color(red: 0.55, green: 0.48, blue: 0.72)
        case .cinemaNeutral: Color(red: 0.86, green: 0.74, blue: 0.48)
        case .warmPrint: Color(red: 0.96, green: 0.62, blue: 0.32)
        case .coolPrint: Color(red: 0.42, green: 0.68, blue: 0.92)
        case .matte: Color(red: 0.70, green: 0.68, blue: 0.62)
        case .densePrint: Color(red: 0.78, green: 0.52, blue: 0.32)
        case .mono: Color(white: 0.78)
        case .noir: Color(white: 0.92)
        case .silverScreen: Color(red: 0.72, green: 0.80, blue: 0.90)
        case .paperPrint: Color(red: 0.86, green: 0.68, blue: 0.42)
        }
    }

    private static func stops(_ values: Double...) -> [Color] {
        values.map { Color(white: $0) }
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}

extension PresetCategory {
    var title: String {
        switch self {
        case .essentials: "Essentials"
        case .correction: "Video Correction"
        case .cinema: "Cinema"
        case .mono: "Black & White"
        }
    }
}

extension ColorPreset {
    var compactName: String {
        switch self {
        case .dim: "Dim"
        case .deepDim: "Deep Dim"
        default: displayName
        }
    }

    var outputBadge: String? {
        switch self {
        case .dim: "78%"
        case .deepDim: "52%"
        default: nil
        }
    }
}
