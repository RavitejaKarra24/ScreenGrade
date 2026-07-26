# ScreenGrade

ScreenGrade is a source-distributed macOS menu-bar utility that applies restrained RGB transfer-curve looks to the main display. It launches in **Neutral** and restores the captured display calibration when reset or quit.

It appears only in the menu bar—there is no Dock icon or main window.

## Requirements

- macOS 15 or later
- Xcode Command Line Tools (free): `xcode-select --install`
- A Mac display supported by Core Graphics display gamma tables

ScreenGrade works locally: it sends no display data, presets, or personal data off your Mac. It is not sandboxed and does not require a paid Apple Developer membership. Mono looks temporarily change the system grayscale display filter and restore its prior setting when the grade is cleared or the app quits.

## Install

ScreenGrade is intentionally distributed as source. A locally built app can be ad-hoc signed without a Developer ID certificate; a downloaded prebuilt app or DMG would still need Apple notarization to avoid Gatekeeper warnings.

```sh
xcode-select --install # only when the Command Line Tools are missing
git clone https://github.com/RavitejaKarra24/ScreenGrade.git
cd ScreenGrade
./install.sh
```

`install.sh` verifies the free Swift toolchain, builds a release app, validates its bundle and ad-hoc signature, stops an older ScreenGrade copy, installs it at `~/Applications/ScreenGrade.app`, removes quarantine only from that locally built app, verifies it again, and launches it. It never uses `sudo` or disables Gatekeeper.

To launch it later:

```sh
open "$HOME/Applications/ScreenGrade.app"
```

### Update or uninstall

From the original clone:

```sh
# Update
git pull --ff-only
./install.sh

# Uninstall (also restores the display calibration by asking the app to quit)
pkill -x ScreenGrade 2>/dev/null || true
rm -rf "$HOME/Applications/ScreenGrade.app"
```

A substantially changed rebuild can cause macOS to request a protected permission again; this is controlled by macOS and cannot be silently granted by an installer.

## Use

Click the ScreenGrade icon in the menu bar, then select a look. Click **Neutral** to restore the captured calibration, or use **Quit** to restore it and close the app.

For the most consistent evaluation, disable True Tone and Night Shift. HDR, protected video, automatic brightness, and external-display calibration can affect the visible result.

## Presets

The panel groups 22 presets by purpose:

- **Essentials:** Neutral, Natural Punch, Open Air, Dim, and Deep Dim
- **Video Correction:** Low-Light Lift, Washed-Out Fix, and Shadow Detail
- **Cinema:** Cinema Neutral, Warm Print, Cool Print, Matte, Dense Print, Golden Hour, Blue Hour, Velvet Night, and Sunwash
- **Black & White:** Mono, Noir, Silver Screen, Paper Print, and High Key

Color looks use Core Graphics per-channel gamma tables. Black-and-white presets enable grayscale and layer a mono film curve on top; Paper Print adds a warm paper cast and Silver Screen a cool silver cast.

ScreenGrade can change output level, contrast, gamma, white balance, and grayscale. It is not a full 3D LUT and cannot independently control saturation or hue for color looks.

## Development

```sh
# Run non-display-changing domain checks
swift run ScreenGradeSelfTests

# Build and validate the distributable app bundle
./scripts/build-app.sh
open "dist/ScreenGrade.app"
```

Key files:

- `Sources/ScreenGrade/` — app lifecycle, menu-bar controller, and SwiftUI panel
- `Sources/ScreenGradeCore/` — presets, curve generation, display integration, and grayscale behavior
- `Resources/Info.plist` — stable bundle identity and menu-bar app configuration
- `scripts/build-app.sh` — builds, packages, ad-hoc signs, and validates `dist/ScreenGrade.app`
- `install.sh` — the supported source-install flow into `~/Applications`

## Limitations

The looks are tuned for the M4 MacBook Air’s P3 Liquid Retina IPS display and intentionally preserve its native white point and near-black detail rather than simulate OLED black levels. They may look different on other panels. Only the main display is graded; resetting or quitting restores the calibration captured when ScreenGrade launched.
