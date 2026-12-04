import ScreenGradeCore
import SwiftUI

// This file deliberately uses no `@State`, `@Environment`, or `#Preview`.
// Those are macros implemented in Xcode's SwiftUI plugin, which the free
// Command Line Tools do not ship. Panel state lives on `GradeSession` instead.

struct GradePopoverView: View {
    let session: GradeSession
    var onRequestClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.isGrading {
                controls
            }
            banner
            Divider()
            looks
            Divider()
            footer
        }
        .frame(width: 340, height: session.panelHeight)
        .onExitCommand(perform: onRequestClose)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(PresetVisuals.accent(for: session.selection).opacity(0.28))
                    .frame(width: 34, height: 34)
                Image(systemName: headerSymbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("ScreenGrade")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text(session.statusLine)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            if session.isGrading {
                Button("Turn Off") {
                    session.turnOff()
                }
                .controlSize(.small)
                .help("Go back to your screen’s own colours")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var headerSymbol: String {
        if session.isPaused || session.isComparing { return "pause.fill" }
        if session.needsAttention { return "exclamationmark.triangle.fill" }
        return session.isGrading ? PresetVisuals.symbolName(for: session.selection) : "camera.filters"
    }

    // MARK: - Strength, compare, pause

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Strength")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int((session.strength * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(session.strength) },
                    set: { session.setStrength(Float($0)) }
                ),
                in: 0...1
            )
            .controlSize(.small)
            .disabled(session.isPaused)
            .accessibilityLabel("Strength of \(session.selection.displayName)")
            .accessibilityValue("\(Int((session.strength * 100).rounded())) percent")

            HStack(spacing: 8) {
                compareButton
                Button(session.isPaused ? "Resume" : "Pause") {
                    session.togglePause()
                }
                .controlSize(.small)
                .help(session.isPaused ? "Bring the look back" : "Show your screen’s own colours until you resume")

                if !session.isPaused {
                    Button("1 Hour") {
                        session.pause(for: 3_600)
                    }
                    .controlSize(.small)
                    .help("Pause for an hour, then bring the look back by itself")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
    }

    /// Press and hold to see the screen without the look; release to bring it back.
    private var compareButton: some View {
        Text(session.isComparing ? "Comparing…" : "Hold to Compare")
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(session.isComparing ? 0.18 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in session.beginCompare() }
                    .onEnded { _ in session.endCompare() }
            )
            .opacity(session.isPaused ? 0.4 : 1)
            .allowsHitTesting(!session.isPaused)
            .help("Hold to see your screen without the look")
            .accessibilityElement()
            .accessibilityLabel(session.isComparing ? "Stop comparing" : "Compare with your screen’s own colours")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                session.isComparing ? session.endCompare() : session.beginCompare()
            }
    }

    // MARK: - Banner (never covers the controls or Quit)

    @ViewBuilder
    private var banner: some View {
        if let preset = session.pendingMonoPreset {
            BannerView(
                symbol: "circle.lefthalf.filled",
                title: "Turn on black & white?",
                message: "\(preset.displayName) switches on the macOS Color Filter for all your screens. ScreenGrade puts your setting back when you turn the look off or quit — and the next time it opens if it was ever force-quit. You can also turn it off in System Settings → Accessibility → Display.",
                primary: BannerButton("Turn On") { session.confirmMono() },
                secondary: BannerButton("Cancel") { session.cancelMono() }
            )
        } else if case let .overridden(reason) = session.status {
            switch reason {
            case .anotherApp:
                BannerView(
                    symbol: "arrow.triangle.2.circlepath",
                    title: "Another app changed your screen colours",
                    message: "ScreenGrade stepped back instead of fighting it. Apps like f.lux, Lunar, or BetterDisplay can do this.",
                    primary: BannerButton("Re-apply") { session.retry() },
                    secondary: BannerButton("Turn Off") { session.turnOff() }
                )
            case .grayscaleTurnedOff:
                BannerView(
                    symbol: "circle.lefthalf.filled",
                    title: "Black & white was turned off",
                    message: "The Color Filter was switched off outside ScreenGrade, so the look is only partly showing.",
                    primary: BannerButton("Turn Back On") { session.retry() },
                    secondary: BannerButton("Turn Off") { session.turnOff() }
                )
            }
        } else if case let .unavailable(error) = session.status {
            BannerView(
                symbol: "exclamationmark.triangle.fill",
                title: "Can’t change this screen",
                message: error.errorDescription ?? "",
                primary: BannerButton("Try Again") { session.retry() },
                secondary: session.isGrading ? BannerButton("Turn Off") { session.turnOff() } : nil
            )
        } else if let message = session.errorMessage {
            BannerView(
                symbol: "exclamationmark.triangle.fill",
                title: "That didn’t work",
                message: message,
                primary: nil,
                secondary: BannerButton("Dismiss") { session.dismissError() }
            )
        }
    }

    // MARK: - Looks

    private var looks: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 18) {
                if !session.favorites.isEmpty {
                    section(title: "Favourites", symbol: "star.fill", presets: session.favorites)
                }
                ForEach(PresetCategory.allCases, id: \.self) { category in
                    section(
                        title: category.title,
                        symbol: PresetVisuals.symbolName(for: category),
                        presets: ColorPreset.allCases.filter { $0.category == category && $0 != .neutral }
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
        }
    }

    private func section(title: String, symbol: String, presets: [ColorPreset]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(0.6)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 6) {
                ForEach(presets, id: \.self) { preset in
                    LookCard(
                        preset: preset,
                        isActive: session.selection == preset,
                        isHovered: session.hoveredPreset == preset,
                        isFavorite: session.isFavorite(preset),
                        reduceMotion: session.reduceMotion,
                        onSelect: { session.select(preset) },
                        onToggleFavorite: { session.toggleFavorite(preset) },
                        onHover: { hovering in
                            if hovering {
                                session.hoveredPreset = preset
                            } else if session.hoveredPreset == preset {
                                session.hoveredPreset = nil
                            }
                        }
                    )
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(session.scopeLine)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("Works offline · nothing leaves your Mac")
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            Button("Quit") {
                session.quit()
            }
            .controlSize(.small)
            .help("Quit ScreenGrade and hand your screen back to macOS")
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - Banner

private struct BannerButton {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
}

private struct BannerView: View {
    let symbol: String
    let title: String
    let message: String
    let primary: BannerButton?
    let secondary: BannerButton?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if let secondary {
                    Button(secondary.title, action: secondary.action)
                        .controlSize(.small)
                }
                if let primary {
                    Button(primary.title, action: primary.action)
                        .controlSize(.small)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Look card

private struct LookCard: View {
    let preset: ColorPreset
    let isActive: Bool
    let isHovered: Bool
    let isFavorite: Bool
    let reduceMotion: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                ToneStrip(preset: preset, isActive: isActive)
                    .frame(width: 52, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(preset.displayName)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .lineLimit(1)

                        if let badge = preset.outputBadge {
                            Text(badge)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.08)))
                                .foregroundStyle(.secondary)
                        }

                        if preset.forcesGrayscale {
                            Image(systemName: "circle.lefthalf.filled")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .help("Uses the macOS black & white Color Filter")
                        }
                    }

                    Text(preset.summary)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                // Room for the favourite star overlaid below.
                Color.clear.frame(width: 18, height: 18)

                ZStack {
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Image(systemName: PresetVisuals.symbolName(for: preset))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 18, height: 18)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(isHovered ? 0.08 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isActive ? Color.accentColor.opacity(0.6) : Color.primary.opacity(isHovered ? 0.14 : 0.07),
                        lineWidth: isActive ? 1.2 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            if isFavorite || isHovered {
                Button(action: onToggleFavorite) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isFavorite ? Color.yellow : Color.secondary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 38)
                .help(isFavorite ? "Remove from Favourites" : "Add to Favourites")
                .accessibilityLabel(isFavorite ? "Remove \(preset.displayName) from Favourites" : "Add \(preset.displayName) to Favourites")
            }
        }
        .onHover(perform: onHover)
        .contextMenu {
            Button(isFavorite ? "Remove from Favourites" : "Add to Favourites", action: onToggleFavorite)
        }
        .accessibilityLabel(preset.displayName)
        .accessibilityValue(isActive ? "Selected. \(preset.summary)" : preset.summary)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: isActive)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }
}

// MARK: - Tone strip

private struct ToneStrip: View {
    let preset: ColorPreset
    let isActive: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(
                LinearGradient(
                    colors: PresetVisuals.toneStops(for: preset),
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isActive ? 0.3 : 0.15), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }
}
