import SwiftUI
import ScreenGradeCore

enum PresetVisuals {
    static func symbolName(for preset: ColorPreset) -> String {
        switch preset {
        case .neutral: "circle"
        case .naturalPunch: "sun.max.fill"
        case .crisp: "target"
        case .deepContrast: "rhombus.fill"
        case .openAir: "wind"
        case .softClarity: "cloud.sun.fill"
        case .brightRoom: "sunrise.fill"
        case .evening: "sunset.fill"
        case .dim: "moon.fill"
        case .deepDim: "moon.zzz.fill"
        case .blockbuster: "popcorn.fill"
        case .bleachBypass: "aqi.medium"
        case .fadedFilm: "film.stack"
        case .crossProcess: "arrow.triangle.swap"
        case .chrome: "camera.aperture"
        case .threeStrip: "camera.filters"
        case .moonlight: "moon.haze.fill"
        case .ember: "flame.circle.fill"
        case .vintageReel: "film.circle"
        case .nordic: "mountain.2.fill"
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
        case .signature: "star.fill"
        case .cinema: "film"
        case .correction: "wand.and.stars"
        case .mono: "circle.lefthalf.filled"
        }
    }

    /// The shadow → highlight character of a grade, measured by pushing a neutral
    /// ramp through the real transfer curve. Deriving this rather than hand-picking
    /// gradient stops means the swatch cannot drift from what the preset does.
    static func toneStops(for preset: ColorPreset) -> [Color] {
        let ramp: [Float] = [0.08, 0.30, 0.52, 0.74, 0.94]

        guard
            let neutralRamp = try? DisplayGammaTable(red: ramp, green: ramp, blue: ramp),
            let graded = try? LUTGenerator.makeTable(from: neutralRamp, preset: preset)
        else {
            return ramp.map { Color(white: Double($0)) }
        }

        return ramp.indices.map { index in
            let red = graded.red[index]
            let green = graded.green[index]
            let blue = graded.blue[index]

            // Mono presets also drive the system grayscale transform, so the strip
            // should show what actually reaches the eye, not the underlying tint.
            guard preset.forcesGrayscale else {
                return Color(red: Double(red), green: Double(green), blue: Double(blue))
            }
            let luma = (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
            return Color(white: Double(luma))
        }
    }

    static func accent(for preset: ColorPreset) -> Color {
        switch preset {
        case .neutral: Color(white: 0.72)
        case .naturalPunch: Color(red: 0.95, green: 0.78, blue: 0.42)
        case .crisp: Color(white: 0.85)
        case .deepContrast: Color(white: 0.45)
        case .openAir: Color(red: 0.68, green: 0.82, blue: 0.80)
        case .softClarity: Color(red: 0.82, green: 0.80, blue: 0.74)
        case .brightRoom: Color(red: 1.0, green: 0.88, blue: 0.45)
        case .evening: Color(red: 0.62, green: 0.58, blue: 0.80)
        case .dim, .deepDim: Color(red: 0.55, green: 0.58, blue: 0.72)
        case .blockbuster: Color(red: 0.98, green: 0.62, blue: 0.28)
        case .bleachBypass: Color(red: 0.80, green: 0.84, blue: 0.88)
        case .fadedFilm: Color(red: 0.78, green: 0.80, blue: 0.86)
        case .crossProcess: Color(red: 0.36, green: 0.86, blue: 0.78)
        case .chrome: Color(red: 0.30, green: 0.72, blue: 0.98)
        case .threeStrip: Color(red: 0.96, green: 0.36, blue: 0.40)
        case .moonlight: Color(red: 0.48, green: 0.66, blue: 1.0)
        case .ember: Color(red: 1.0, green: 0.56, blue: 0.20)
        case .vintageReel: Color(red: 0.88, green: 0.70, blue: 0.44)
        case .nordic: Color(red: 0.62, green: 0.82, blue: 0.94)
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
}

extension ColorPreset {
    var compactName: String {
        switch self {
        case .dim: "Dim"
        case .deepDim: "Deep Dim"
        case .ember: "Ember"
        default: displayName
        }
    }

    var outputBadge: String? {
        switch self {
        case .evening: "78%"
        case .dim: "80%"
        case .deepDim: "60%"
        case .ember: "82%"
        default: nil
        }
    }
}
