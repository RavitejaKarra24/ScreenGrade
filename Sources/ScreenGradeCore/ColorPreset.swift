import Foundation

public enum PresetCategory: String, CaseIterable, Sendable {
    case essentials
    case correction
    case cinema
    case comfort
    case stylized

    public var displayName: String {
        switch self {
        case .essentials: "ESSENTIALS"
        case .correction: "VIDEO CORRECTION"
        case .cinema: "CINEMA"
        case .comfort: "COMFORT"
        case .stylized: "STYLIZED"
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
    case warmCinema
    case tealAndAmber
    case goldenHour
    case vintageFade

    case readingPaper
    case lateNight
    case candlelight

    case coolSteel
    case moonlight
    case roseTint

    public var category: PresetCategory {
        switch self {
        case .neutral, .naturalPunch, .soft, .dim, .deepDim:
            .essentials
        case .brightenDarkVideo, .washedOutFix, .deepBlacks:
            .correction
        case .cinemaNeutral, .warmCinema, .tealAndAmber, .goldenHour, .vintageFade:
            .cinema
        case .readingPaper, .lateNight, .candlelight:
            .comfort
        case .coolSteel, .moonlight, .roseTint:
            .stylized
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
        case .warmCinema: "Warm Cinema"
        case .tealAndAmber: "Teal & Amber"
        case .goldenHour: "Golden Hour"
        case .vintageFade: "Vintage Fade"
        case .readingPaper: "Reading Paper"
        case .lateNight: "Late Night"
        case .candlelight: "Candlelight"
        case .coolSteel: "Cool Steel"
        case .moonlight: "Moonlight"
        case .roseTint: "Rose Tint"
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
        case .cinemaNeutral: "A balanced film curve without a color cast"
        case .warmCinema: "Mild theatrical warmth with controlled contrast"
        case .tealAndAmber: "Cooler shadows and warmer highlights"
        case .goldenHour: "Strong amber warmth and lifted highlights"
        case .vintageFade: "Raised blacks, warm whites, and softer contrast"
        case .readingPaper: "Soft, paper-like warmth for long reading"
        case .lateNight: "Deep warm tone inspired by 3400K lighting"
        case .candlelight: "Very warm, low-output night viewing"
        case .coolSteel: "Crisp blue-steel contrast"
        case .moonlight: "Dim, cool, and shadow-heavy"
        case .roseTint: "A subtle magenta-pink wash"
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
            LUTParameters(
                gamma: 1.04,
                contrast: 0.32,
                highlightAdjustment: -0.02
            )
        case .warmCinema:
            LUTParameters(
                gamma: 1.02,
                contrast: 0.28,
                channelGains: RGBAdjustment(red: 1, green: 0.95, blue: 0.84),
                highlightAdjustment: -0.02
            )
        case .tealAndAmber:
            LUTParameters(
                gamma: 1.03,
                contrast: 0.35,
                channelGains: RGBAdjustment(red: 1, green: 0.98, blue: 0.94),
                shadowTint: RGBAdjustment(red: -0.035, green: 0.012, blue: 0.055),
                highlightTint: RGBAdjustment(red: 0.045, green: 0.012, blue: -0.04)
            )
        case .goldenHour:
            LUTParameters(
                gamma: 0.98,
                contrast: 0.18,
                channelGains: RGBAdjustment(red: 1, green: 0.90, blue: 0.68),
                highlightAdjustment: 0.03,
                highlightTint: RGBAdjustment(red: 0.035, green: 0.01, blue: -0.03)
            )
        case .vintageFade:
            LUTParameters(
                gamma: 0.92,
                contrast: -0.08,
                outputLevel: 0.92,
                channelGains: RGBAdjustment(red: 1, green: 0.91, blue: 0.78),
                blackLift: 0.025,
                shadowAdjustment: 0.06,
                highlightAdjustment: -0.07,
                shadowTint: RGBAdjustment(red: 0.012, green: 0.018, blue: 0.025),
                highlightTint: RGBAdjustment(red: 0.025, green: 0.005, blue: -0.025)
            )
        case .readingPaper:
            LUTParameters(
                gamma: 0.98,
                contrast: -0.10,
                outputLevel: 0.88,
                channelGains: RGBAdjustment(red: 1, green: 0.88, blue: 0.70)
            )
        case .lateNight:
            LUTParameters(
                gamma: 1.02,
                contrast: 0.05,
                outputLevel: 0.72,
                channelGains: RGBAdjustment(red: 1, green: 0.75, blue: 0.48)
            )
        case .candlelight:
            LUTParameters(
                gamma: 1.05,
                contrast: 0.08,
                outputLevel: 0.58,
                channelGains: RGBAdjustment(red: 1, green: 0.62, blue: 0.28)
            )
        case .coolSteel:
            LUTParameters(
                gamma: 1.02,
                contrast: 0.40,
                channelGains: RGBAdjustment(red: 0.78, green: 0.91, blue: 1),
                shadowTint: RGBAdjustment(red: -0.02, green: 0.005, blue: 0.025)
            )
        case .moonlight:
            LUTParameters(
                gamma: 1.08,
                contrast: 0.22,
                outputLevel: 0.66,
                channelGains: RGBAdjustment(red: 0.62, green: 0.78, blue: 1),
                shadowTint: RGBAdjustment(red: -0.025, green: 0, blue: 0.035)
            )
        case .roseTint:
            LUTParameters(
                gamma: 0.98,
                contrast: 0.12,
                outputLevel: 0.92,
                channelGains: RGBAdjustment(red: 1, green: 0.80, blue: 0.88),
                highlightTint: RGBAdjustment(red: 0.025, green: -0.02, blue: 0.01)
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
