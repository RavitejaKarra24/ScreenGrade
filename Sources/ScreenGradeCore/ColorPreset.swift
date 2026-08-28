import Foundation

public enum PresetCategory: String, CaseIterable, Sendable {
    case essentials
    case signature
    case cinema
    case correction
    case mono

    public var title: String {
        switch self {
        case .essentials: "Essentials"
        case .signature: "Signature"
        case .cinema: "Cinema"
        case .correction: "Video Correction"
        case .mono: "Black & White"
        }
    }

    /// Looks whose job is accuracy, not character. These stay near the panel's
    /// calibrated white point; the expressive categories are free to leave it.
    public var isRestrained: Bool {
        self == .essentials || self == .correction
    }
}

public enum ColorPreset: String, CaseIterable, Hashable, Sendable {
    case neutral
    case naturalPunch
    case crisp
    case deepContrast
    case openAir
    case softClarity
    case brightRoom
    case evening
    case dim
    case deepDim

    case blockbuster
    case bleachBypass
    case fadedFilm
    case crossProcess
    case chrome
    case threeStrip
    case moonlight
    case ember
    case vintageReel
    case nordic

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
        case .neutral, .naturalPunch, .crisp, .deepContrast, .openAir,
             .softClarity, .brightRoom, .evening, .dim, .deepDim:
            .essentials
        case .blockbuster, .bleachBypass, .fadedFilm, .crossProcess, .chrome,
             .threeStrip, .moonlight, .ember, .vintageReel, .nordic:
            .signature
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
        default: .neutral
        }
    }

    public var displayName: String {
        switch self {
        case .neutral: "Neutral"
        case .naturalPunch: "Natural Punch"
        case .crisp: "Crisp"
        case .deepContrast: "Deep Contrast"
        case .openAir: "Open Air"
        case .softClarity: "Soft Clarity"
        case .brightRoom: "Bright Room"
        case .evening: "Evening — 78%"
        case .dim: "Dim — 80%"
        case .deepDim: "Deep Dim — 60%"
        case .blockbuster: "Blockbuster"
        case .bleachBypass: "Bleach Bypass"
        case .fadedFilm: "Faded Film"
        case .crossProcess: "Cross Process"
        case .chrome: "Chrome"
        case .threeStrip: "Three-Strip"
        case .moonlight: "Moonlight"
        case .ember: "Ember — 82%"
        case .vintageReel: "Vintage Reel"
        case .nordic: "Nordic"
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
        case .crisp: "The everyday sweet spot between Natural Punch and Washed-Out Fix"
        case .deepContrast: "Maximum clean density for flat sources — still no cast"
        case .openAir: "Open midtones and gentle highlight roll-off — never flat"
        case .softClarity: "A gentle midtone lift with mild contrast for relaxed viewing"
        case .brightRoom: "Fight daylight glare with open mids and firm contrast"
        case .evening: "Night-time contrast that keeps its punch at lower output"
        case .dim: "Moderately lower the entire display output"
        case .deepDim: "Strong dimming for a dark room"
        case .blockbuster: "Teal shadows against warm skin — the modern trailer look"
        case .bleachBypass: "Silver, hard, and stripped back — retained-silver contrast"
        case .fadedFilm: "Milky blue shadows and cream highlights, like aged stock"
        case .crossProcess: "Cyan shadows and acid highlights from a deliberate mis-develop"
        case .chrome: "Punchy transparency film — deep blues, snapping highlights"
        case .threeStrip: "Saturated primaries and inky separation from early color"
        case .moonlight: "Cool, dim, and open — night without losing the picture"
        case .ember: "Deep amber warmth for late reading; far past Night Shift"
        case .vintageReel: "Sun-bleached seventies print with warm, lifted blacks"
        case .nordic: "Cool daylight, clean whites, and calm restrained contrast"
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

        // MARK: Essentials
        //
        // The M4 MacBook Air's calibrated P3 IPS panel rewards tonal shaping, not
        // large color shifts. These curves preserve the native white point and
        // avoid pretending its LCD black floor is OLED.
        case .naturalPunch:
            LUTParameters(contrast: 0.14)
        case .crisp:
            // Halfway between Natural Punch and Washed-Out Fix: enough density for
            // text to feel anchored and video to feel dimensional, without the
            // commitment of either neighbor.
            LUTParameters(
                gamma: 1.02,
                contrast: 0.22,
                shadowAdjustment: -0.008,
                highlightAdjustment: -0.022
            )
        case .deepContrast:
            // A step past Washed-Out Fix for genuinely flat sources. The pivot sits
            // just below center so the added density lands in the shadows, and the
            // shoulder rolls off so highlights never clip on the bright IPS panel.
            LUTParameters(
                gamma: 1.05,
                contrast: 0.44,
                contrastPivot: 0.49,
                shadowAdjustment: -0.01,
                highlightAdjustment: -0.025
            )
        case .openAir:
            // Brighter mids and a calm shoulder, while retaining enough contrast to feel dimensional.
            LUTParameters(
                gamma: 0.975,
                contrast: 0.08,
                shadowAdjustment: 0.018,
                highlightAdjustment: -0.035
            )
        case .softClarity:
            // For long sessions: the toe opens so dark UI recedes less harshly,
            // while a mild S keeps the image from reading as merely dimmed.
            LUTParameters(
                gamma: 0.97,
                contrast: 0.10,
                shadowAdjustment: 0.018,
                highlightAdjustment: -0.03
            )
        case .brightRoom:
            // Daylight washes an LCD out from both ends: glare flattens blacks and
            // the panel's own reflection lifts them further. Opening the mids and
            // adding firm contrast restores separation without straining whites.
            LUTParameters(
                gamma: 0.94,
                contrast: 0.20,
                shadowAdjustment: 0.028,
                highlightAdjustment: -0.015
            )
        case .evening:
            // What Dim should feel like at night: output lowered to a comfortable
            // level first, then gamma and contrast restored so the grade keeps the
            // punch of Natural Punch instead of going soft the way dimming alone does.
            LUTParameters(
                gamma: 1.04,
                contrast: 0.24,
                outputLevel: 0.78,
                shadowAdjustment: -0.005,
                highlightAdjustment: -0.02
            )
        case .dim:
            LUTParameters(gamma: 1.02, contrast: 0.03, outputLevel: 0.80)
        case .deepDim:
            LUTParameters(gamma: 1.04, contrast: 0.05, outputLevel: 0.60)

        // MARK: Signature
        //
        // These looks use the full engine: per-channel gamma and contrast, a
        // shifted contrast pivot, per-channel black lift, and three-way tinting.
        // A 1D per-channel table still cannot touch saturation directly, so
        // apparent saturation is built by letting the channel curves diverge —
        // which is how a real film stock produces its palette anyway.
        case .blockbuster:
            // Teal pulled into the toe, warmth held in the mids and highlights, so
            // skin stays believable while the background goes cold.
            LUTParameters(
                gamma: 1.01,
                contrast: 0.30,
                contrastPivot: 0.46,
                channelGains: RGBAdjustment(red: 1.0, green: 0.985, blue: 0.965),
                channelContrast: RGBAdjustment(red: 1.06, green: 1.0, blue: 0.92),
                shadowAdjustment: -0.012,
                highlightAdjustment: -0.028,
                shadowTint: RGBAdjustment(red: -0.014, green: 0, blue: 0.020),
                midtoneTint: RGBAdjustment(red: 0.008, green: 0.002, blue: -0.010),
                highlightTint: RGBAdjustment(red: 0.014, green: 0.004, blue: -0.016)
            )
        case .bleachBypass:
            // Retained silver: very steep, pivot low so the density lands in the
            // shadows, and the channels kept close together so it reads desaturated.
            LUTParameters(
                gamma: 1.05,
                contrast: 0.52,
                contrastPivot: 0.47,
                channelGains: RGBAdjustment(red: 0.985, green: 0.99, blue: 0.995),
                channelContrast: RGBAdjustment(red: 1.0, green: 1.0, blue: 1.04),
                shadowAdjustment: -0.030,
                highlightAdjustment: -0.015,
                highlightTint: RGBAdjustment(red: -0.004, green: 0.001, blue: 0.006)
            )
        case .fadedFilm:
            // The signature of aged stock is a blue toe that never reaches black.
            // Per-channel black lift is what makes this possible at all.
            LUTParameters(
                gamma: 0.985,
                contrast: 0.08,
                contrastPivot: 0.53,
                channelGains: RGBAdjustment(red: 1.0, green: 0.99, blue: 0.97),
                blackLift: 0.010,
                channelBlackLift: RGBAdjustment(red: 0.006, green: 0.010, blue: 0.020),
                shadowAdjustment: 0.010,
                highlightAdjustment: -0.040,
                midtoneTint: RGBAdjustment(red: 0.006, green: 0.002, blue: -0.006),
                highlightTint: RGBAdjustment(red: 0.008, green: 0.003, blue: -0.008)
            )
        case .crossProcess:
            // Developing slide film in print chemistry wrecks the blue curve.
            // Blue gets a flatter contrast, a raised gamma, and a lifted toe.
            // The toe has to be generous: a gamma above 1 and the contrast blend
            // both eat into it, so 0.038 in lands closer to 0.025 on screen.
            LUTParameters(
                contrast: 0.34,
                contrastPivot: 0.44,
                channelGains: RGBAdjustment(red: 1.0, green: 0.985, blue: 0.955),
                channelGamma: RGBAdjustment(red: 0.96, green: 1.0, blue: 1.04),
                channelContrast: RGBAdjustment(red: 1.15, green: 1.0, blue: 0.75),
                channelBlackLift: RGBAdjustment(red: 0, green: 0.010, blue: 0.038),
                shadowAdjustment: -0.010,
                highlightAdjustment: -0.020,
                shadowTint: RGBAdjustment(red: -0.016, green: 0.004, blue: 0.018),
                highlightTint: RGBAdjustment(red: 0.016, green: 0.008, blue: -0.020)
            )
        case .chrome:
            // Transparency film: steep everywhere, with red and blue climbing
            // hard while green is held back. That green suppression is what gives
            // slide stock its magenta-leaning bite instead of just more contrast.
            LUTParameters(
                gamma: 1.02,
                contrast: 0.36,
                contrastPivot: 0.48,
                channelGains: RGBAdjustment(red: 1.0, green: 0.972, blue: 0.99),
                channelContrast: RGBAdjustment(red: 1.10, green: 0.94, blue: 1.14),
                shadowAdjustment: -0.022,
                highlightAdjustment: -0.030,
                shadowTint: RGBAdjustment(red: -0.006, green: -0.002, blue: 0.010),
                highlightTint: RGBAdjustment(red: 0.004, green: -0.002, blue: -0.002)
            )
        case .threeStrip:
            // Early three-strip color lived on red against cyan. Green is pulled
            // down hard in both gain and contrast so the primaries fight, and the
            // shadows go cyan while the mids and highlights stay red-forward.
            LUTParameters(
                gamma: 1.03,
                contrast: 0.42,
                contrastPivot: 0.47,
                channelGains: RGBAdjustment(red: 1.0, green: 0.955, blue: 0.975),
                channelContrast: RGBAdjustment(red: 1.18, green: 0.92, blue: 1.12),
                shadowAdjustment: -0.025,
                highlightAdjustment: -0.022,
                shadowTint: RGBAdjustment(red: -0.004, green: -0.006, blue: 0.012),
                midtoneTint: RGBAdjustment(red: 0.012, green: -0.006, blue: -0.004),
                highlightTint: RGBAdjustment(red: 0.012, green: 0, blue: -0.010)
            )
        case .moonlight:
            // Day-for-night: dim and cool, but the toe opens so the picture never
            // disappears into the panel's black floor.
            LUTParameters(
                gamma: 0.96,
                contrast: 0.20,
                contrastPivot: 0.44,
                outputLevel: 0.78,
                channelGains: RGBAdjustment(red: 0.90, green: 0.95, blue: 1.0),
                channelContrast: RGBAdjustment(red: 1.0, green: 1.0, blue: 0.95),
                blackLift: 0.004,
                shadowAdjustment: 0.020,
                highlightAdjustment: -0.030,
                shadowTint: RGBAdjustment(red: -0.014, green: -0.004, blue: 0.016),
                highlightTint: RGBAdjustment(red: -0.008, green: 0, blue: 0.010)
            )
        case .ember:
            // Much further than Night Shift goes: blue down to 80%, output down to
            // 82%, and a warm midtone push so text stays legible rather than muddy.
            LUTParameters(
                gamma: 0.99,
                contrast: 0.10,
                contrastPivot: 0.52,
                outputLevel: 0.82,
                channelGains: RGBAdjustment(red: 1.0, green: 0.93, blue: 0.80),
                blackLift: 0.006,
                shadowAdjustment: 0.014,
                highlightAdjustment: -0.030,
                midtoneTint: RGBAdjustment(red: 0.010, green: 0.002, blue: -0.012)
            )
        case .vintageReel:
            // Sun-bleached print: blacks lifted warmest in red, and contrast
            // almost gone so the lifted toe is what carries the look.
            LUTParameters(
                gamma: 0.97,
                contrast: 0.06,
                contrastPivot: 0.55,
                outputLevel: 0.96,
                channelGains: RGBAdjustment(red: 1.0, green: 0.965, blue: 0.90),
                blackLift: 0.014,
                channelBlackLift: RGBAdjustment(red: 0.010, green: 0.006, blue: 0.004),
                shadowAdjustment: 0.016,
                highlightAdjustment: -0.045,
                midtoneTint: RGBAdjustment(red: 0.010, green: 0.004, blue: -0.008),
                highlightTint: RGBAdjustment(red: 0.012, green: 0.004, blue: -0.012)
            )
        case .nordic:
            // Overcast daylight: cool but never cyan, with a high pivot and a
            // small toe lift so the image stays soft instead of clinical.
            LUTParameters(
                gamma: 0.995,
                contrast: 0.16,
                contrastPivot: 0.52,
                channelGains: RGBAdjustment(red: 0.965, green: 0.985, blue: 1.0),
                channelContrast: RGBAdjustment(red: 1.0, green: 1.0, blue: 0.96),
                blackLift: 0.006,
                shadowAdjustment: 0.010,
                highlightAdjustment: -0.030,
                shadowTint: RGBAdjustment(red: -0.008, green: -0.002, blue: 0.010),
                highlightTint: RGBAdjustment(red: -0.006, green: 0.002, blue: 0.006)
            )

        // MARK: Video correction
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

        // MARK: Cinema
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

        // MARK: Black & white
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
    /// Applied to every channel before `channelGamma` scales it per channel.
    public let gamma: Float
    /// Strength of the S-curve, blended toward the shape held at `contrastPivot`.
    public let contrast: Float
    /// The tone the S-curve holds fixed. 0.5 is a symmetric curve.
    public let contrastPivot: Float
    public let outputLevel: Float
    public let channelGains: RGBAdjustment
    /// Per-channel multiplier on `gamma`. Diverging channel curves are what
    /// create apparent saturation in a 1D per-channel table.
    public let channelGamma: RGBAdjustment
    /// Per-channel multiplier on `contrast`.
    public let channelContrast: RGBAdjustment
    public let blackLift: Float
    /// Added to `blackLift` per channel — the basis of faded-stock toes.
    public let channelBlackLift: RGBAdjustment
    public let shadowAdjustment: Float
    public let highlightAdjustment: Float
    public let shadowTint: RGBAdjustment
    public let midtoneTint: RGBAdjustment
    public let highlightTint: RGBAdjustment

    public static let identity = LUTParameters()

    public init(
        gamma: Float = 1,
        contrast: Float = 0,
        contrastPivot: Float = 0.5,
        outputLevel: Float = 1,
        channelGains: RGBAdjustment = .one,
        channelGamma: RGBAdjustment = .one,
        channelContrast: RGBAdjustment = .one,
        blackLift: Float = 0,
        channelBlackLift: RGBAdjustment = .zero,
        shadowAdjustment: Float = 0,
        highlightAdjustment: Float = 0,
        shadowTint: RGBAdjustment = .zero,
        midtoneTint: RGBAdjustment = .zero,
        highlightTint: RGBAdjustment = .zero
    ) {
        self.gamma = gamma
        self.contrast = contrast
        self.contrastPivot = contrastPivot
        self.outputLevel = outputLevel
        self.channelGains = channelGains
        self.channelGamma = channelGamma
        self.channelContrast = channelContrast
        self.blackLift = blackLift
        self.channelBlackLift = channelBlackLift
        self.shadowAdjustment = shadowAdjustment
        self.highlightAdjustment = highlightAdjustment
        self.shadowTint = shadowTint
        self.midtoneTint = midtoneTint
        self.highlightTint = highlightTint
    }
}
