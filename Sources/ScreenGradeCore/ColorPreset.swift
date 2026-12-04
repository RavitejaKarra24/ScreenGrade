import Foundation

public enum PresetCategory: String, CaseIterable, Sendable {
    case everyday
    case night
    case film
    case cinema
    case mono

    public var title: String {
        switch self {
        case .everyday: "Everyday"
        case .night: "Night"
        case .film: "Film Looks"
        case .cinema: "Cinema Tones"
        case .mono: "Black & White"
        }
    }

    /// Looks whose job is accuracy, not character. These stay near the panel's
    /// calibrated white point; the expressive categories are free to leave it.
    public var isRestrained: Bool {
        self == .everyday
    }
}

/// Raw values are persisted (remembered look, favourites, per-look strength),
/// so a case is never renamed — only added or removed.
public enum ColorPreset: String, CaseIterable, Hashable, Sendable {
    case neutral

    // Everyday — a contrast ladder first, then the situational fixes.
    case naturalPunch
    case crisp
    case washedOutFix
    case deepContrast
    case softClarity
    case brightRoom
    case lowLightLift

    // Night
    case evening
    case dim
    case deepDim
    case ember
    case moonlight

    // Film looks
    case blockbuster
    case bleachBypass
    case fadedFilm
    case crossProcess
    case chrome
    case threeStrip
    case vintageReel
    case nordic

    // Cinema tones
    case warmPrint
    case coolPrint
    case densePrint
    case matte
    case blueHour
    case velvetNight
    case sunwash

    // Black & white
    case mono
    case noir
    case silverScreen
    case paperPrint
    case highKey

    public var category: PresetCategory {
        switch self {
        case .neutral, .naturalPunch, .crisp, .washedOutFix, .deepContrast,
             .softClarity, .brightRoom, .lowLightLift:
            .everyday
        case .evening, .dim, .deepDim, .ember, .moonlight:
            .night
        case .blockbuster, .bleachBypass, .fadedFilm, .crossProcess, .chrome,
             .threeStrip, .vintageReel, .nordic:
            .film
        case .warmPrint, .coolPrint, .densePrint, .matte, .blueHour,
             .velvetNight, .sunwash:
            .cinema
        case .mono, .noir, .silverScreen, .paperPrint, .highKey:
            .mono
        }
    }

    /// Black & white looks also turn on the system grayscale filter. A 1D
    /// per-channel curve cannot desaturate on its own.
    public var forcesGrayscale: Bool {
        category == .mono
    }

    /// Resolves persisted preset identifiers, migrating looks retired in v1.1
    /// to their closest surviving equivalent so saved preferences and
    /// favourites keep working across upgrades.
    public static func migrated(from rawValue: String) -> ColorPreset? {
        if let direct = ColorPreset(rawValue: rawValue) {
            return direct
        }
        switch rawValue {
        case "openAir": return .softClarity
        case "shadowDetail": return .naturalPunch
        case "cinemaNeutral": return .crisp
        case "goldenHour": return .warmPrint
        default: return nil
        }
    }

    /// Precomputed non-neutral presets grouped by category in display order.
    public static let presetsByCategory: [(category: PresetCategory, presets: [ColorPreset])] =
        PresetCategory.allCases.map { category in
            (category, allCases.filter { $0.category == category && $0 != .neutral })
        }

    public var displayName: String {
        switch self {
        case .neutral: "Off"
        case .naturalPunch: "Natural Punch"
        case .crisp: "Crisp"
        case .washedOutFix: "Washed-Out Fix"
        case .deepContrast: "Deep Contrast"
        case .softClarity: "Soft Clarity"
        case .brightRoom: "Bright Room"
        case .lowLightLift: "Low-Light Lift"
        case .evening: "Evening"
        case .dim: "Dim"
        case .deepDim: "Deep Dim"
        case .ember: "Ember"
        case .moonlight: "Moonlight"
        case .blockbuster: "Blockbuster"
        case .bleachBypass: "Bleach Bypass"
        case .fadedFilm: "Faded Film"
        case .crossProcess: "Cross Process"
        case .chrome: "Chrome"
        case .threeStrip: "Three-Strip"
        case .vintageReel: "Vintage Reel"
        case .nordic: "Nordic"
        case .warmPrint: "Warm Print"
        case .coolPrint: "Cool Print"
        case .densePrint: "Dense Print"
        case .matte: "Matte"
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

    /// What the look does for you, not how it does it.
    public var summary: String {
        switch self {
        case .neutral: "Your screen’s own colours, untouched"
        case .naturalPunch: "A light contrast boost — everyday video and photos look a little richer"
        case .crisp: "A step up from Natural Punch — text feels anchored, video more solid"
        case .washedOutFix: "Brings back depth when video or the screen looks grey and flat"
        case .deepContrast: "The strongest clean contrast, for very flat video — no colour cast"
        case .softClarity: "Easier on the eyes for long sessions — softer shadows, calmer whites"
        case .brightRoom: "For sunny rooms — opens up the middle tones so things stay readable"
        case .lowLightLift: "Makes dark video easier to see without blowing out bright parts"
        case .evening: "Dimmer for the evening, but keeps its contrast so it doesn’t look washed out"
        case .dim: "Turns the whole screen down a little"
        case .deepDim: "Much darker, for a dark room"
        case .ember: "Very warm and dim for late-night reading — much further than Night Shift"
        case .moonlight: "Dim and cool for night viewing, without losing the picture"
        case .blockbuster: "Cool shadows and warm skin, like a modern movie trailer"
        case .bleachBypass: "Hard, gritty, and slightly drained of colour — good for games and action"
        case .fadedFilm: "Soft, faded colour with bluish shadows, like old film"
        case .crossProcess: "Bold, strange colour — cyan shadows and acid-yellow highlights"
        case .chrome: "Punchy and vivid, with deep blues and bright highlights"
        case .threeStrip: "Strong reds against cyan, like very early colour films"
        case .vintageReel: "Warm, sun-faded seventies look with soft blacks"
        case .nordic: "Cool, clean daylight with calm contrast"
        case .warmPrint: "A gentle cream warmth with soft highlights"
        case .coolPrint: "A clean, slightly cool look"
        case .densePrint: "Richer, deeper middle tones with a hint of warmth"
        case .matte: "Lifted blacks and soft contrast for a modern matte finish"
        case .blueHour: "Blue-tinted shadows for a calm, evening feel"
        case .velvetNight: "More shadow detail at night, with a cool tone"
        case .sunwash: "Faded, warm, and soft, like a print left in the sun"
        case .mono: "Black & white with clean, natural contrast"
        case .noir: "Black & white with deep blacks and hard contrast"
        case .silverScreen: "Black & white with silvery blacks and soft, bright whites"
        case .paperPrint: "Soft, faded black & white, like an old photo print"
        case .highKey: "Bright, airy black & white with gentle shadows"
        }
    }

    public var parameters: LUTParameters {
        switch self {
        case .neutral:
            .identity

        // MARK: Everyday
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
        case .softClarity:
            // For long sessions: the toe opens so dark UI recedes less harshly and
            // the shoulder rolls whites back, while a mild S keeps the image from
            // reading as merely dimmed. (Absorbs the old Open Air, which sat
            // 1.5/255 away from this and 1.3/255 away from no grade at all.)
            LUTParameters(
                gamma: 0.95,
                contrast: 0.06,
                blackLift: 0.006,
                shadowAdjustment: 0.03,
                highlightAdjustment: -0.05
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

        // MARK: Film looks (plus Moonlight and Ember, which live under Night)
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

        // MARK: Everyday — situational fixes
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

        // MARK: Cinema tones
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
            // A real matte finish: the toe lifts far enough to read as a choice,
            // not a mistake, and the shoulder rolls whites back to meet it.
            LUTParameters(
                gamma: 1.0,
                contrast: 0.12,
                blackLift: 0.03,
                shadowAdjustment: 0.01,
                highlightAdjustment: -0.05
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
            // Silver-screen projection: a lifted, silvery toe and a soft shoulder
            // under a firmer S than Mono, so it separates from Mono in tone alone.
            LUTParameters(
                gamma: 0.97,
                contrast: 0.32,
                contrastPivot: 0.47,
                channelGains: RGBAdjustment(red: 0.985, green: 0.995, blue: 1),
                blackLift: 0.025,
                highlightAdjustment: -0.06,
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
