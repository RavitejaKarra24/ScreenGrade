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
    case soft
    case dim
    case deepDim

    case brightenDarkVideo
    case washedOutFix
    case deepBlacks

    case cinemaNeutral
    case warmPrint
    case coolPrint
    case matte
    case densePrint

    case mono
    case noir
    case silverScreen
    case paperPrint

    public var category: PresetCategory {
        switch self {
        case .neutral, .naturalPunch, .soft, .dim, .deepDim:
            .essentials
        case .brightenDarkVideo, .washedOutFix, .deepBlacks:
            .correction
        case .cinemaNeutral, .warmPrint, .coolPrint, .matte, .densePrint:
            .cinema
        case .mono, .noir, .silverScreen, .paperPrint:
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
        case .mono, .noir: .neutral
        default: .neutral
        }
    }

    public var displayName: String {
        switch self {
        case .neutral: "Neutral"
        case .naturalPunch: "Natural Punch"
        case .soft: "Soft"
        case .dim: "Dim — 78%"
        case .deepDim: "Deep Dim — 52%"
        case .brightenDarkVideo: "Brighten Dark Video"
        case .washedOutFix: "Washed-Out Fix"
        case .deepBlacks: "Deep Blacks"
        case .cinemaNeutral: "Cinema Neutral"
        case .warmPrint: "Warm Print"
        case .coolPrint: "Cool Print"
        case .matte: "Matte"
        case .densePrint: "Dense Print"
        case .mono: "Mono"
        case .noir: "Noir"
        case .silverScreen: "Silver Screen"
        case .paperPrint: "Paper Print"
        }
    }

    public var summary: String {
        switch self {
        case .neutral: "Restore the display’s original calibration"
        case .naturalPunch: "A restrained contrast boost for everyday video"
        case .soft: "Gentler contrast and smoother highlights"
        case .dim: "Moderately lower the entire display output"
        case .deepDim: "Strong dimming for a dark room"
        case .brightenDarkVideo: "Open shadows without blowing out highlights"
        case .washedOutFix: "Restore contrast and midtone depth"
        case .deepBlacks: "Dark, punchy blacks for flat-looking video"
        case .cinemaNeutral: "Balanced film curve — clean, no cast"
        case .warmPrint: "Quiet cream warmth with soft highlight roll-off"
        case .coolPrint: "Clean steel-cool grade for daylight and night"
        case .matte: "Lifted toe, softer contrast, modern matte finish"
        case .densePrint: "Richer midtones and deeper print density"
        case .mono: "True grayscale with a clean, modern curve"
        case .noir: "True grayscale — crushed blacks, hard contrast"
        case .silverScreen: "True grayscale — classic studio silver look"
        case .paperPrint: "True grayscale with warm paper / sepia tint"
        }
    }

    public var parameters: LUTParameters {
        switch self {
        case .neutral:
            .identity
        case .naturalPunch:
            LUTParameters(contrast: 0.22)
        case .soft:
            LUTParameters(
                gamma: 0.98,
                contrast: -0.28,
                shadowAdjustment: 0.04,
                highlightAdjustment: -0.04
            )
        case .dim:
            LUTParameters(gamma: 1.03, contrast: 0.05, outputLevel: 0.78)
        case .deepDim:
            LUTParameters(gamma: 1.07, contrast: 0.08, outputLevel: 0.52)
        case .brightenDarkVideo:
            LUTParameters(
                gamma: 0.82,
                contrast: 0.08,
                shadowAdjustment: 0.08,
                highlightAdjustment: -0.05
            )
        case .washedOutFix:
            LUTParameters(
                gamma: 1.08,
                contrast: 0.65,
                shadowAdjustment: -0.03
            )
        case .deepBlacks:
            LUTParameters(
                gamma: 1.12,
                contrast: 0.78,
                shadowAdjustment: -0.05,
                highlightAdjustment: -0.03
            )
        case .cinemaNeutral:
            // Clean projection curve — density and roll-off, no white-balance shift.
            LUTParameters(
                gamma: 1.05,
                contrast: 0.36,
                shadowAdjustment: -0.02,
                highlightAdjustment: -0.03
            )
        case .warmPrint:
            // Theatrical cream, not orange. Gains stay close to unity.
            LUTParameters(
                gamma: 1.04,
                contrast: 0.30,
                channelGains: RGBAdjustment(red: 1.0, green: 0.975, blue: 0.915),
                shadowAdjustment: -0.015,
                highlightAdjustment: -0.03,
                shadowTint: RGBAdjustment(red: 0.006, green: 0, blue: -0.008),
                highlightTint: RGBAdjustment(red: 0.01, green: 0.003, blue: -0.012)
            )
        case .coolPrint:
            // Modern steel-cool — readable skin, no cyan cast.
            LUTParameters(
                gamma: 1.05,
                contrast: 0.34,
                channelGains: RGBAdjustment(red: 0.95, green: 0.975, blue: 1.0),
                shadowAdjustment: -0.02,
                highlightAdjustment: -0.03,
                shadowTint: RGBAdjustment(red: -0.01, green: 0, blue: 0.012),
                highlightTint: RGBAdjustment(red: -0.006, green: 0.002, blue: 0.008)
            )
        case .matte:
            // Soft print with a lifted toe — calm, contemporary.
            LUTParameters(
                gamma: 0.99,
                contrast: 0.10,
                blackLift: 0.016,
                shadowAdjustment: 0.02,
                highlightAdjustment: -0.045
            )
        case .densePrint:
            // Heavier midtone density, whisper of warmth, controlled highlights.
            LUTParameters(
                gamma: 1.09,
                contrast: 0.42,
                channelGains: RGBAdjustment(red: 1.0, green: 0.988, blue: 0.965),
                shadowAdjustment: -0.03,
                highlightAdjustment: -0.04
            )
        case .mono:
            LUTParameters(
                gamma: 1.04,
                contrast: 0.30,
                shadowAdjustment: -0.015,
                highlightAdjustment: -0.025
            )
        case .noir:
            LUTParameters(
                gamma: 1.18,
                contrast: 0.95,
                shadowAdjustment: -0.08,
                highlightAdjustment: -0.06
            )
        case .silverScreen:
            LUTParameters(
                gamma: 1.02,
                contrast: 0.38,
                channelGains: RGBAdjustment(red: 0.97, green: 0.99, blue: 1),
                blackLift: 0.014,
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.045,
                highlightTint: RGBAdjustment(red: -0.01, green: 0.005, blue: 0.015)
            )
        case .paperPrint:
            LUTParameters(
                gamma: 0.97,
                contrast: 0.18,
                outputLevel: 0.94,
                channelGains: RGBAdjustment(red: 1, green: 0.90, blue: 0.72),
                blackLift: 0.022,
                shadowAdjustment: 0.03,
                highlightAdjustment: -0.05,
                shadowTint: RGBAdjustment(red: 0.015, green: 0.005, blue: -0.02),
                highlightTint: RGBAdjustment(red: 0.03, green: 0.01, blue: -0.03)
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
