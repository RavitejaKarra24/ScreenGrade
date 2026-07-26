import Foundation

public enum PresetCategory: String, CaseIterable, Sendable {
    case essentials
    case correction
    case cinema
    case mono

    public var displayName: String {
        switch self {
        case .essentials: "ESSENTIALS"
        case .correction: "VIDEO CORRECTION"
        case .cinema: "CINEMA"
        case .mono: "BLACK & WHITE"
        }
    }
}

public enum ColorPreset: String, CaseIterable, Hashable, Sendable {
    case neutral
    case naturalPunch
    case openAir
    case dim
    case deepDim

    case lowLightLift
    case washedOutFix
    case shadowDetail

    case cinemaNeutral
    case warmPrint
    case coolPrint
    case matte
    case densePrint
    case goldenHour
    case blueHour
    case velvetNight
    case sunwash

    case mono
    case noir
    case silverScreen
    case paperPrint
    case highKey

    public var category: PresetCategory {
        switch self {
        case .neutral, .naturalPunch, .openAir, .dim, .deepDim:
            .essentials
        case .lowLightLift, .washedOutFix, .shadowDetail:
            .correction
        case .cinemaNeutral, .warmPrint, .coolPrint, .matte, .densePrint,
             .goldenHour, .blueHour, .velvetNight, .sunwash:
            .cinema
        case .mono, .noir, .silverScreen, .paperPrint, .highKey:
            .mono
        }
    }

    /// True mono looks also enable the system grayscale transform.
    public var forcesGrayscale: Bool {
        category == .mono
    }

    public var grayscaleTint: GrayscaleTint {
        switch self {
        case .paperPrint: .warm
        case .silverScreen: .silver
        case .mono, .noir, .highKey: .neutral
        default: .neutral
        }
    }

    public var displayName: String {
        switch self {
        case .neutral: "Neutral"
        case .naturalPunch: "Natural Punch"
        case .openAir: "Open Air"
        case .dim: "Dim — 80%"
        case .deepDim: "Deep Dim — 60%"
        case .lowLightLift: "Low-Light Lift"
        case .washedOutFix: "Washed-Out Fix"
        case .shadowDetail: "Shadow Detail"
        case .cinemaNeutral: "Cinema Neutral"
        case .warmPrint: "Warm Print"
        case .coolPrint: "Cool Print"
        case .matte: "Matte"
        case .densePrint: "Dense Print"
        case .goldenHour: "Golden Hour"
        case .blueHour: "Blue Hour"
        case .velvetNight: "Velvet Night"
        case .sunwash: "Sunwash"
        case .mono: "Mono"
        case .noir: "Noir"
        case .silverScreen: "Silver Screen"
        case .paperPrint: "Paper Print"
        case .highKey: "High Key"
        }
    }

    public var summary: String {
        switch self {
        case .neutral: "Restore the display’s original calibration"
        case .naturalPunch: "A restrained contrast boost for everyday video"
        case .openAir: "Open midtones and gentle highlight roll-off — never flat"
        case .dim: "Moderately lower the entire display output"
        case .deepDim: "Strong dimming for a dark room"
        case .lowLightLift: "Reveal low-light detail while protecting bright sources"
        case .washedOutFix: "Restore contrast and midtone depth"
        case .shadowDetail: "Ground the image while keeping detail in the near blacks"
        case .cinemaNeutral: "Balanced film curve — clean, no cast"
        case .warmPrint: "Quiet cream warmth with soft highlight roll-off"
        case .coolPrint: "Clean steel-cool grade for daylight and night"
        case .matte: "Lifted toe, softer contrast, modern matte finish"
        case .densePrint: "Richer midtones and deeper print density"
        case .goldenHour: "Honeyed highlights and rich, late-afternoon depth"
        case .blueHour: "Cobalt shadows and a quiet, luminous night sky"
        case .velvetNight: "Open night detail with cool shadows and velvet blacks"
        case .sunwash: "Faded sun, warm whites, and an archival print finish"
        case .mono: "True grayscale with a clean, modern curve"
        case .noir: "True grayscale — crushed blacks, hard contrast"
        case .silverScreen: "True grayscale — classic studio silver look"
        case .paperPrint: "True grayscale with warm paper / sepia tint"
        case .highKey: "True grayscale — airy whites and delicate shadow separation"
        }
    }

    public var parameters: LUTParameters {
        switch self {
        case .neutral:
            .identity
        // The M4 MacBook Air's calibrated P3 IPS panel rewards tonal shaping, not large color shifts.
        // These curves preserve the native white point and avoid pretending its LCD black floor is OLED.
        case .naturalPunch:
            LUTParameters(contrast: 0.14)
        case .openAir:
            // Brighter mids and a calm shoulder, while retaining enough contrast to feel dimensional.
            LUTParameters(
                gamma: 0.975,
                contrast: 0.08,
                shadowAdjustment: 0.018,
                highlightAdjustment: -0.035
            )
        case .dim:
            LUTParameters(gamma: 1.02, contrast: 0.03, outputLevel: 0.80)
        case .deepDim:
            LUTParameters(gamma: 1.04, contrast: 0.05, outputLevel: 0.60)
        case .lowLightLift:
            // Lift the toe for an IPS panel without washing its native black floor into grey.
            LUTParameters(
                gamma: 0.90,
                contrast: 0.12,
                blackLift: 0.002,
                shadowAdjustment: 0.035,
                highlightAdjustment: -0.035
            )
        case .washedOutFix:
            LUTParameters(
                gamma: 1.04,
                contrast: 0.34,
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.02
            )
        case .shadowDetail:
            // A grounded toe with separation below middle grey — depth without crushed information.
            LUTParameters(
                gamma: 1.01,
                contrast: 0.26,
                blackLift: 0.003,
                shadowAdjustment: 0.024,
                highlightAdjustment: -0.02
            )
        case .cinemaNeutral:
            // Clean projection curve — density and roll-off, no white-balance shift.
            LUTParameters(
                gamma: 1.02,
                contrast: 0.22,
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.025
            )
        case .warmPrint:
            // Theatrical cream, not orange. The calibrated P3 white point gets only a 3% trim.
            LUTParameters(
                gamma: 1.02,
                contrast: 0.22,
                channelGains: RGBAdjustment(red: 1.0, green: 0.99, blue: 0.97),
                shadowAdjustment: -0.008,
                highlightAdjustment: -0.025,
                shadowTint: RGBAdjustment(red: 0.003, green: 0, blue: -0.004),
                highlightTint: RGBAdjustment(red: 0.005, green: 0.002, blue: -0.006)
            )
        case .coolPrint:
            // Modern steel-cool — readable skin, no cyan cast.
            LUTParameters(
                gamma: 1.02,
                contrast: 0.22,
                channelGains: RGBAdjustment(red: 0.98, green: 0.99, blue: 1.0),
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.025,
                shadowTint: RGBAdjustment(red: -0.005, green: 0, blue: 0.006),
                highlightTint: RGBAdjustment(red: -0.003, green: 0.001, blue: 0.004)
            )
        case .matte:
            // A small toe lift is enough on IPS; more would amplify the panel's native glow.
            LUTParameters(
                gamma: 1.0,
                contrast: 0.10,
                blackLift: 0.008,
                shadowAdjustment: 0.012,
                highlightAdjustment: -0.035
            )
        case .densePrint:
            // Heavier midtone density, whisper of warmth, controlled highlights.
            LUTParameters(
                gamma: 1.04,
                contrast: 0.28,
                channelGains: RGBAdjustment(red: 1.0, green: 0.995, blue: 0.98),
                shadowAdjustment: -0.018,
                highlightAdjustment: -0.03
            )
        case .goldenHour:
            // Late afternoon warmth, restrained to protect the Air's accurate neutral highlights.
            LUTParameters(
                gamma: 1.0,
                contrast: 0.22,
                channelGains: RGBAdjustment(red: 1.0, green: 0.992, blue: 0.975),
                shadowAdjustment: -0.006,
                highlightAdjustment: -0.03,
                shadowTint: RGBAdjustment(red: 0.004, green: 0.001, blue: -0.005),
                highlightTint: RGBAdjustment(red: 0.006, green: 0.002, blue: -0.007)
            )
        case .blueHour:
            // Blue in the shadows, not on every pixel — skin and neutral highlights stay believable.
            LUTParameters(
                gamma: 0.99,
                contrast: 0.18,
                channelGains: RGBAdjustment(red: 0.98, green: 0.99, blue: 1.0),
                shadowAdjustment: 0.008,
                highlightAdjustment: -0.03,
                shadowTint: RGBAdjustment(red: -0.007, green: 0, blue: 0.008),
                highlightTint: RGBAdjustment(red: -0.002, green: 0.001, blue: 0.003)
            )
        case .velvetNight:
            // Night viewing without murky blacks: detail opens in the lower stops then falls into a cool toe.
            LUTParameters(
                gamma: 0.94,
                contrast: 0.16,
                channelGains: RGBAdjustment(red: 0.98, green: 0.99, blue: 1.0),
                blackLift: 0.003,
                shadowAdjustment: 0.024,
                highlightAdjustment: -0.035,
                shadowTint: RGBAdjustment(red: -0.006, green: 0, blue: 0.008),
                highlightTint: RGBAdjustment(red: -0.002, green: 0.001, blue: 0.003)
            )
        case .sunwash:
            // A sun-faded print: elevated blacks, cream whites, and deliberately restrained contrast.
            LUTParameters(
                gamma: 0.985,
                contrast: 0.05,
                channelGains: RGBAdjustment(red: 1.0, green: 0.992, blue: 0.975),
                blackLift: 0.01,
                shadowAdjustment: 0.014,
                highlightAdjustment: -0.04,
                shadowTint: RGBAdjustment(red: 0.004, green: 0.001, blue: -0.004),
                highlightTint: RGBAdjustment(red: 0.006, green: 0.002, blue: -0.005)
            )
        case .mono:
            LUTParameters(
                gamma: 1.02,
                contrast: 0.22,
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.02
            )
        case .noir:
            LUTParameters(
                gamma: 1.10,
                contrast: 0.58,
                shadowAdjustment: -0.035,
                highlightAdjustment: -0.04
            )
        case .silverScreen:
            LUTParameters(
                gamma: 1.01,
                contrast: 0.26,
                channelGains: RGBAdjustment(red: 0.985, green: 0.995, blue: 1),
                blackLift: 0.008,
                shadowAdjustment: -0.006,
                highlightAdjustment: -0.035,
                highlightTint: RGBAdjustment(red: -0.004, green: 0.002, blue: 0.006)
            )
        case .paperPrint:
            LUTParameters(
                gamma: 0.985,
                contrast: 0.12,
                outputLevel: 0.97,
                channelGains: RGBAdjustment(red: 1, green: 0.96, blue: 0.90),
                blackLift: 0.012,
                shadowAdjustment: 0.018,
                highlightAdjustment: -0.04,
                shadowTint: RGBAdjustment(red: 0.006, green: 0.002, blue: -0.008),
                highlightTint: RGBAdjustment(red: 0.012, green: 0.004, blue: -0.014)
            )
        case .highKey:
            LUTParameters(
                gamma: 0.94,
                contrast: 0.06,
                blackLift: 0.012,
                shadowAdjustment: 0.018,
                highlightAdjustment: -0.035
            )
        }
    }
}

public struct RGBAdjustment: Equatable, Sendable {
    public let red: Float
    public let green: Float
    public let blue: Float

    public static let one = RGBAdjustment(red: 1, green: 1, blue: 1)
    public static let zero = RGBAdjustment(red: 0, green: 0, blue: 0)

    public init(red: Float, green: Float, blue: Float) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct LUTParameters: Equatable, Sendable {
    public let gamma: Float
    public let contrast: Float
    public let outputLevel: Float
    public let channelGains: RGBAdjustment
    public let blackLift: Float
    public let shadowAdjustment: Float
    public let highlightAdjustment: Float
    public let shadowTint: RGBAdjustment
    public let highlightTint: RGBAdjustment

    public static let identity = LUTParameters()

    public init(
        gamma: Float = 1,
        contrast: Float = 0,
        outputLevel: Float = 1,
        channelGains: RGBAdjustment = .one,
        blackLift: Float = 0,
        shadowAdjustment: Float = 0,
        highlightAdjustment: Float = 0,
        shadowTint: RGBAdjustment = .zero,
        highlightTint: RGBAdjustment = .zero
    ) {
        self.gamma = gamma
        self.contrast = contrast
        self.outputLevel = outputLevel
        self.channelGains = channelGains
        self.blackLift = blackLift
        self.shadowAdjustment = shadowAdjustment
        self.highlightAdjustment = highlightAdjustment
        self.shadowTint = shadowTint
        self.highlightTint = highlightTint
    }
}
