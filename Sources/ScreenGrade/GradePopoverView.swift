import SwiftUI
import ScreenGradeCore

struct GradePopoverView: View {
    @Bindable var session: GradeSession
    var onRequestClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.55)
            scrollBody
            Divider().opacity(0.55)
            footer
        }
        .frame(width: 340, height: 560)
        .background(PopoverBackground())
        .overlay {
            if let message = session.errorMessage {
                errorBanner(message)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.22), value: session.errorMessage)
        .animation(.snappy(duration: 0.22), value: session.activePreset)
        .preferredColorScheme(.dark)
        .onExitCommand(perform: onRequestClose)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(PresetVisuals.accent(for: session.activePreset).opacity(0.22))
                    .frame(width: 36, height: 36)
                Image(systemName: "camera.filters")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PresetVisuals.accent(for: session.activePreset))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("ScreenGrade")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.92))

                HStack(spacing: 6) {
                    Circle()
                        .fill(session.isGrading ? PresetVisuals.accent(for: session.activePreset) : Color.secondary.opacity(0.45))
                        .frame(width: 6, height: 6)
                    Text(session.activePreset.compactName)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(session.activePreset.category.title)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button {
                session.reset()
            } label: {
                Text("Neutral")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(session.isGrading ? Color.white.opacity(0.12) : Color.white.opacity(0.05))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(session.isGrading ? 0.16 : 0.08), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!session.isGrading)
            .opacity(session.isGrading ? 1 : 0.45)
            .help("Restore the display’s original calibration")
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var scrollBody: some View {
        ScrollView(.vertical, showsIndicators: true) {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(PresetCategory.allCases, id: \.self) { category in
                    categorySection(category)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
        }
    }

    private func categorySection(_ category: PresetCategory) -> some View {
        let presets = ColorPreset.allCases.filter { $0.category == category }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: PresetVisuals.symbolName(for: category))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(category.title.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 6) {
                ForEach(presets, id: \.self) { preset in
                    LookCard(
                        preset: preset,
                        isActive: session.activePreset == preset
                    ) {
                        session.apply(preset)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(session.isGrading ? "Grade live on main display" : "Display at native calibration")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button("Quit") {
                session.quit()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .help("Quit ScreenGrade and restore Neutral")
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack {
            Spacer()
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Couldn’t apply look")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                    Text(message)
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    session.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.82))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
            )
            .padding(12)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Look card

private struct LookCard: View {
    let preset: ColorPreset
    let isActive: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ToneStrip(preset: preset, isActive: isActive)
                    .frame(width: 52, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(preset.compactName)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.95))
                            .lineLimit(1)

                        if let badge = preset.outputBadge {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                                .foregroundStyle(.secondary)
                        }

                        if preset.forcesGrayscale {
                            Image(systemName: "circle.lefthalf.filled")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .help("True grayscale")
                        }
                    }

                    Text(preset.summary)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                ZStack {
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(PresetVisuals.accent(for: preset))
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(systemName: PresetVisuals.symbolName(for: preset))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 16, height: 16)
                    }
                }
                .frame(width: 18, height: 18)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(cardBackground)
            .overlay(cardBorder)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(
                color: isActive
                    ? PresetVisuals.accent(for: preset).opacity(0.18)
                    : .clear,
                radius: isActive ? 10 : 0,
                y: isActive ? 2 : 0
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .accessibilityLabel(preset.compactName)
        .accessibilityValue(isActive ? "Selected" : preset.summary)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .animation(.snappy(duration: 0.22), value: isActive)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                isActive
                    ? PresetVisuals.accent(for: preset).opacity(0.14)
                    : Color.white.opacity(isHovered ? 0.07 : 0.035)
            )
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(
                isActive
                    ? PresetVisuals.accent(for: preset).opacity(0.55)
                    : Color.white.opacity(isHovered ? 0.12 : 0.06),
                lineWidth: isActive ? 1.2 : 1
            )
    }
}

// MARK: - Tone strip

private struct ToneStrip: View {
    let preset: ColorPreset
    let isActive: Bool

    var body: some View {
        let stops = PresetVisuals.toneStops(for: preset)

        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: stops,
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

            // Soft film-edge vignette so the strip feels like a print strip.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.black.opacity(0.35), lineWidth: 0.8)
                .blendMode(.multiply)
                .opacity(0.5)

            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(isActive ? 0.28 : 0.14),
                    lineWidth: 1
                )

            // Tiny tick marks — like a contact sheet edge.
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { index in
                    if index > 0 {
                        Rectangle()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 1, height: 8)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 6)
        }
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .accessibilityHidden(true)
    }
}

// MARK: - Background

private struct PopoverBackground: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)

            // Warm dark grade-bay wash so it feels like a color suite, not a form.
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.10, blue: 0.12).opacity(0.92),
                    Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.96)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle top highlight.
            LinearGradient(
                colors: [
                    Color.white.opacity(0.06),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .center
            )
        }
    }
}
