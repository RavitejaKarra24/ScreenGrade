import AppKit
import Observation
import ScreenGradeCore
import SwiftUI

// This file deliberately uses no `@State`, `@Environment`, or `#Preview`.
// Those are macros implemented in Xcode's SwiftUI plugin, which the free
// Command Line Tools do not ship. View-local hover state lives in
// `PopoverHoverState` (per-card observable flags) instead of the root session.

struct CardHoverID: Hashable {
    let section: String
    let preset: ColorPreset
}

@MainActor
@Observable
final class CardHoverFlag {
    var isHovered = false
}

/// Isolates hover invalidation to the 1–2 cards the pointer actually enters or
/// leaves, while keeping Favourites and Category copies completely independent.
@MainActor
final class PopoverHoverState {
    private var flags: [CardHoverID: CardHoverFlag] = [:]

    func flag(for id: CardHoverID) -> CardHoverFlag {
        if let existing = flags[id] {
            return existing
        }
        let created = CardHoverFlag()
        flags[id] = created
        return created
    }

    func clearAll() {
        for flag in flags.values where flag.isHovered {
            flag.isHovered = false
        }
    }
}

struct GradePopoverView: View {
    let session: GradeSession
    let hoverState: PopoverHoverState
    var onRequestClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.isGrading {
                controls
            }
            banners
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
                if session.isStrengthStaged {
                    Text("· applies on Re-apply")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text("\(Int((session.strength * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(session.strength) },
                    set: { session.setStrength(Float($0), commit: false) }
                ),
                in: 0...1,
                onEditingChanged: { editing in
                    if !editing {
                        session.setStrength(session.strength, commit: true)
                    }
                }
            )
            .controlSize(.small)
            .disabled(session.isPaused)
            .accessibilityLabel("Strength of \(session.selection.displayName)")
            .accessibilityValue("\(Int((session.strength * 100).rounded())) percent")

            HStack(spacing: 8) {
                HoldToCompareControl(
                    isComparing: session.isComparing,
                    isDisabled: session.isPaused || session.isStrengthStaged,
                    onBegin: { session.beginCompare() },
                    onEnd: { session.endCompare() }
                )
                .fixedSize()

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

    // MARK: - Banners (never cover the controls or Quit)

    @ViewBuilder
    private var banners: some View {
        primaryBanner
        if let loginError = session.loginItemError {
            BannerView(
                symbol: "gear.badge.xmark",
                title: "Launch at Login couldn’t be updated",
                message: loginError,
                primary: BannerButton("Open Login Items…") { session.openLoginItemsSettings() },
                secondary: BannerButton("Dismiss") { session.dismissLoginItemError() }
            )
        }
        if let handoff = session.handoffWarning {
            BannerView(
                symbol: "display.trianglebadge.exclamationmark",
                title: "Previous display couldn’t be restored",
                message: handoff,
                primary: nil,
                secondary: BannerButton("Dismiss") { session.dismissHandoffWarning() }
            )
        }
    }

    @ViewBuilder
    private var primaryBanner: some View {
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
                    message: "The Color Filter was changed outside ScreenGrade, so ScreenGrade stepped back to respect your setting.",
                    primary: BannerButton("Turn Back On") { session.retry() },
                    secondary: BannerButton("Turn Off") { session.turnOff() }
                )
            }
        } else if case let .degraded(error) = session.status {
            BannerView(
                symbol: "exclamationmark.triangle.fill",
                title: "Needs your attention",
                message: error.errorDescription ?? "ScreenGrade couldn’t finish restoring the display.",
                primary: error == .grayscaleRestoreFailed
                    ? BannerButton("Color Filters Settings…") { session.openAccessibilityColorFiltersSettings() }
                    : BannerButton("Try Again") { session.retry() },
                secondary: error == .grayscaleRestoreFailed
                    ? BannerButton("I Fixed It") { session.discardGrayscaleRecoveryRecord() }
                    : (session.isGrading ? BannerButton("Turn Off") { session.turnOff() } : nil)
            )
        } else if case let .unverified(error) = session.status {
            BannerView(
                symbol: "questionmark.circle.fill",
                title: "Couldn’t confirm this look on screen",
                message: error.errorDescription ?? "The display didn’t let ScreenGrade read back its colour table to confirm the change.",
                primary: BannerButton("Check Again") { session.retry() },
                secondary: session.isGrading ? BannerButton("Turn Off") { session.turnOff() } : nil
            )
        } else if case let .unavailable(error) = session.status {
            let retryLabel = session.retryTargetName.map { "Try \($0) Again" } ?? "Try Again"
            BannerView(
                symbol: "exclamationmark.triangle.fill",
                title: "Can’t change this screen",
                message: error.errorDescription ?? "",
                primary: BannerButton(retryLabel) { session.retry() },
                secondary: (session.isGrading || session.pendingRetryPreset != nil)
                    ? BannerButton("Turn Off") { session.turnOff() }
                    : nil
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
                    section(id: "favorites", title: "Favourites", symbol: "star.fill", presets: session.favorites)
                }
                ForEach(ColorPreset.presetsByCategory, id: \.category) { group in
                    section(
                        id: group.category.rawValue,
                        title: group.category.title,
                        symbol: PresetVisuals.symbolName(for: group.category),
                        presets: group.presets
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
        }
    }

    private func section(id sectionID: String, title: String, symbol: String, presets: [ColorPreset]) -> some View {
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
                    let hoverFlag = hoverState.flag(for: CardHoverID(section: sectionID, preset: preset))
                    LookCard(
                        preset: preset,
                        isActive: session.selection == preset,
                        hoverFlag: hoverFlag,
                        isFavorite: session.isFavorite(preset),
                        reduceMotion: session.reduceMotion,
                        onSelect: { session.select(preset) },
                        onToggleFavorite: { session.toggleFavorite(preset) }
                    )
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(session.scopeLine)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Works offline · nothing leaves your Mac")
                    .lineLimit(1)
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)

            Spacer(minLength: 6)

            settingsMenu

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

    private var settingsMenu: some View {
        Menu {
            switch session.launchAtLoginState {
            case .enabled:
                Button {
                    session.toggleLaunchAtLogin()
                } label: {
                    Label("Launch at Login", systemImage: "checkmark")
                }
            case .requiresApproval:
                Button("Approve Launch at Login…") {
                    session.openLoginItemsSettings()
                }
                Button("Turn Off Launch at Login") {
                    session.unregisterLaunchAtLogin()
                }
            case .disabled, .unavailable:
                Button("Launch at Login") {
                    session.toggleLaunchAtLogin()
                }
            }

            Divider()

            Button("Open Color Filters Settings…") {
                session.openAccessibilityColorFiltersSettings()
            }

            Divider()

            Text(StatusBarController.versionLine)
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings & version info")
        .accessibilityLabel("Settings")
    }
}

// MARK: - Cancellation-safe Hold to Compare control (AppKit-backed)

/// AppKit button that tracks pointer press-and-hold reliably across gesture
/// cancellations (focus loss, Mission Control, Spaces switch, right-click,
/// window close) and also supports keyboard/VoiceOver toggling via Space/Return.
private struct HoldToCompareControl: NSViewRepresentable {
    let isComparing: Bool
    let isDisabled: Bool
    let onBegin: () -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> HoldCompareButton {
        let button = HoldCompareButton()
        button.onBegin = onBegin
        button.onEnd = onEnd
        button.update(isComparing: isComparing, isDisabled: isDisabled)
        return button
    }

    func updateNSView(_ nsView: HoldCompareButton, context: Context) {
        nsView.onBegin = onBegin
        nsView.onEnd = onEnd
        nsView.update(isComparing: isComparing, isDisabled: isDisabled)
    }
}

@MainActor
private final class HoldCompareButton: NSButton {
    var onBegin: (() -> Void)?
    var onEnd: (() -> Void)?

    private var isComparingState = false
    private var isHoldingPointer = false
    private var observers: [NSObjectProtocol] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .rounded
        controlSize = .small
        font = .systemFont(ofSize: 11, weight: .medium)
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(keyboardToggle)
        toolTip = "Hold to see your screen without the look (or press Space to toggle)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(isComparing: Bool, isDisabled: Bool) {
        isComparingState = isComparing
        isEnabled = !isDisabled
        title = isComparing ? "Comparing…" : "Hold to Compare"
        setAccessibilityLabel(isComparing ? "Stop comparing" : "Compare with your screen’s own colours")
        invalidateIntrinsicContentSize()
        if isDisabled, isHoldingPointer {
            finishPointerHold()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeCancellationObservers()
        if window == nil {
            if isHoldingPointer || isComparingState {
                finishPointerHold()
            }
            return
        }

        let center = NotificationCenter.default
        if let window {
            observers.append(center.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.finishPointerHold() }
            })
        }
        observers.append(center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishPointerHold() }
        })
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isHoldingPointer = true
        highlight(true)
        onBegin?()

        // Track pointer events synchronously until mouseUp or focus/cancellation
        // so leaving the button, right-clicking, or switching Spaces never leaves
        // compare mode stuck on.
        guard let window else {
            finishPointerHold()
            return
        }

        while isHoldingPointer {
            guard let nextEvent = window.nextEvent(
                matching: [.leftMouseUp, .leftMouseDragged, .rightMouseDown, .otherMouseDown, .keyDown, .appKitDefined],
                until: .distantFuture,
                inMode: .eventTracking,
                dequeue: true
            ) else {
                break
            }

            switch nextEvent.type {
            case .leftMouseDragged:
                continue
            case .leftMouseUp, .rightMouseDown, .otherMouseDown:
                finishPointerHold()
            case .keyDown:
                if nextEvent.keyCode == 53 { // Escape
                    finishPointerHold()
                }
            case .appKitDefined:
                if nextEvent.subtype == .applicationDeactivated || nextEvent.subtype == .windowExposed {
                    finishPointerHold()
                }
            default:
                break
            }
        }
        finishPointerHold()
    }

    override func cancelOperation(_ sender: Any?) {
        finishPointerHold()
    }

    @objc
    private func keyboardToggle() {
        guard isEnabled, !isHoldingPointer else { return }
        if isComparingState {
            onEnd?()
        } else {
            onBegin?()
        }
    }

    private func finishPointerHold() {
        let wasHolding = isHoldingPointer
        isHoldingPointer = false
        highlight(false)
        if wasHolding || isComparingState {
            onEnd?()
        }
    }

    private func removeCancellationObservers() {
        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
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
    let hoverFlag: CardHoverFlag
    let isFavorite: Bool
    let reduceMotion: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        let isHovered = hoverFlag.isHovered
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
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isFavorite ? Color.yellow : Color.secondary)
                    .opacity((isFavorite || isHovered) ? 1 : 0.28)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 38)
            .help(isFavorite ? "Remove from Favourites" : "Add to Favourites")
            .accessibilityLabel(isFavorite ? "Remove \(preset.displayName) from Favourites" : "Add \(preset.displayName) to Favourites")
        }
        .onHover { hovering in
            if hoverFlag.isHovered != hovering {
                hoverFlag.isHovered = hovering
            }
        }
        .contextMenu {
            Button(isFavorite ? "Remove from Favourites" : "Add to Favourites", action: onToggleFavorite)
        }
        .accessibilityLabel(preset.displayName)
        .accessibilityValue(isActive ? "Selected. \(preset.summary)" : preset.summary)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityAction(named: isFavorite ? "Remove from Favourites" : "Add to Favourites", onToggleFavorite)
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
