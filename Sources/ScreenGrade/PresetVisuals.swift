import SwiftUI
import ScreenGradeCore

enum PresetVisuals {
    static func symbolName(for preset: ColorPreset) -> String {
        switch preset {
        case .neutral: "circle"
        case .naturalPunch: "sun.max.fill"
        case .openAir: "wind"
        case .dim: "moon.fill"
        case .deepDim: "moon.zzz.fill"
        case .lowLightLift: "lightbulb.max.fill"
        case .washedOutFix: "drop.degreesign.fill"
        case .shadowDetail: "circle.inset.filled"
        case .cinemaNeutral: "film"
        case .warmPrint: "flame.fill"
        case .coolPrint: "snowflake"
        case .matte: "rectangle.dashed"
        case .densePrint: "square.fill.on.square.fill"
        case .goldenHour: "sun.horizon.fill"
        case .blueHour: "moon.stars.fill"
        case .velvetNight: "sparkles"
        case .sunwash: "sun.haze.fill"
        case .mono: "circle.lefthalf.filled"
        case .noir: "theatermasks.fill"
        case .silverScreen: "sparkles.rectangle.stack"
        case .paperPrint: "doc.richtext"
        case .highKey: "circle.dotted"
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
        case .openAir:
            [
                rgb(0.10, 0.11, 0.12),
                rgb(0.31, 0.33, 0.34),
                rgb(0.57, 0.58, 0.57),
                rgb(0.78, 0.78, 0.74),
                rgb(0.94, 0.93, 0.86)
            ]
        case .dim:
            stops(0.06, 0.22, 0.39, 0.58, 0.80)
        case .deepDim:
            stops(0.05, 0.17, 0.30, 0.44, 0.60)
        case .lowLightLift:
            [
                rgb(0.09, 0.10, 0.12),
                rgb(0.30, 0.31, 0.33),
                rgb(0.58, 0.57, 0.54),
                rgb(0.79, 0.76, 0.70),
                rgb(0.94, 0.91, 0.83)
            ]
        case .washedOutFix:
            [
                rgb(0.03, 0.03, 0.04),
                rgb(0.18, 0.17, 0.16),
                rgb(0.42, 0.40, 0.36),
                rgb(0.70, 0.66, 0.58),
                rgb(0.96, 0.94, 0.88)
            ]
        case .shadowDetail:
            [
                rgb(0.04, 0.05, 0.06),
                rgb(0.17, 0.18, 0.19),
                rgb(0.43, 0.42, 0.39),
                rgb(0.72, 0.68, 0.60),
                rgb(0.94, 0.91, 0.83)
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
        case .goldenHour:
            [
                rgb(0.08, 0.05, 0.03),
                rgb(0.28, 0.17, 0.09),
                rgb(0.58, 0.38, 0.20),
                rgb(0.87, 0.67, 0.38),
                rgb(0.99, 0.91, 0.70)
            ]
        case .blueHour:
            [
                rgb(0.02, 0.04, 0.10),
                rgb(0.08, 0.16, 0.30),
                rgb(0.26, 0.40, 0.62),
                rgb(0.56, 0.70, 0.88),
                rgb(0.88, 0.94, 1.0)
            ]
        case .velvetNight:
            [
                rgb(0.02, 0.03, 0.07),
                rgb(0.10, 0.13, 0.23),
                rgb(0.28, 0.34, 0.48),
                rgb(0.58, 0.64, 0.74),
                rgb(0.88, 0.88, 0.84)
            ]
        case .sunwash:
            [
                rgb(0.18, 0.14, 0.11),
                rgb(0.36, 0.30, 0.24),
                rgb(0.60, 0.52, 0.42),
                rgb(0.80, 0.72, 0.60),
                rgb(0.96, 0.90, 0.78)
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
        case .highKey:
            stops(0.15, 0.37, 0.62, 0.82, 0.96)
        }
    }

    static func accent(for preset: ColorPreset) -> Color {
        switch preset {
        case .neutral: Color(white: 0.72)
        case .naturalPunch: Color(red: 0.95, green: 0.78, blue: 0.42)
        case .openAir: Color(red: 0.68, green: 0.82, blue: 0.80)
        case .dim, .deepDim: Color(red: 0.55, green: 0.58, blue: 0.72)
        case .lowLightLift: Color(red: 0.98, green: 0.86, blue: 0.45)
        case .washedOutFix: Color(red: 0.86, green: 0.62, blue: 0.38)
        case .shadowDetail: Color(red: 0.68, green: 0.58, blue: 0.80)
        case .cinemaNeutral: Color(red: 0.86, green: 0.74, blue: 0.48)
        case .warmPrint: Color(red: 0.96, green: 0.62, blue: 0.32)
        case .coolPrint: Color(red: 0.42, green: 0.68, blue: 0.92)
        case .matte: Color(red: 0.70, green: 0.68, blue: 0.62)
        case .densePrint: Color(red: 0.78, green: 0.52, blue: 0.32)
        case .goldenHour: Color(red: 1.0, green: 0.68, blue: 0.30)
        case .blueHour: Color(red: 0.38, green: 0.62, blue: 1.0)
        case .velvetNight: Color(red: 0.58, green: 0.60, blue: 0.94)
        case .sunwash: Color(red: 0.90, green: 0.74, blue: 0.48)
        case .mono: Color(white: 0.78)
        case .noir: Color(white: 0.92)
        case .silverScreen: Color(red: 0.72, green: 0.80, blue: 0.90)
        case .paperPrint: Color(red: 0.86, green: 0.68, blue: 0.42)
        case .highKey: Color(white: 0.96)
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
        case .dim: "80%"
        case .deepDim: "60%"
        default: nil
        }
    }
}
