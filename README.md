# ScreenGrade

ScreenGrade is a macOS menu-bar utility that applies restrained RGB transfer-curve looks to the main display. It launches in **Neutral** and restores the captured display calibration when reset or quit.

It appears only in the menu bar—there is no Dock icon or main window.

- **Just want to use it?** Read [Install and use](#install-and-use).
- **Want to read or change the code?** Read [For developers](#for-developers).

Requirements: macOS 15 or later, on an Apple silicon or Intel Mac.

---

# Install and use

This section is for everyone. You do not need Xcode, a developer account, or the Terminal.

ScreenGrade is not notarized by Apple, because notarization requires a paid Apple Developer membership. macOS will therefore refuse to open it the first time and ask you to confirm. Steps 3 to 5 below are that confirmation. You only do them once.

### 1. Download

Download **[ScreenGrade.zip](https://github.com/RavitejaKarra24/ScreenGrade/raw/main/ScreenGrade.zip)** from this repository, then double-click it in your Downloads folder to unzip it.

### 2. Move it to Applications

Drag `ScreenGrade.app` into your **Applications** folder.

### 3. Open it, and let macOS say no

Double-click `ScreenGrade.app`. macOS shows a message like *"Apple could not verify 'ScreenGrade' is free of malware that may harm your Mac or compromise your privacy."*

Click **Done**. This is expected — it means the app has not paid for Apple's notarization, not that anything is wrong with it.

### 4. Allow it in System Settings

Open **System Settings > Privacy & Security**, scroll down to the **Security** section, and next to *"ScreenGrade" was blocked to protect your Mac* click **Open Anyway**. Confirm with Touch ID or your password.

### 5. Open it again

Double-click `ScreenGrade.app` once more and click **Open Anyway** in the final dialog. It launches, and every later launch is normal — macOS will not ask again.

The **ScreenGrade icon appears in your menu bar**, at the top-right of the screen. There is no window and no Dock icon; that icon is the whole app.

### 6. Use it

Click the menu-bar icon to open the panel, then click a look to apply it to your display.

- **Neutral** puts your display back to the calibration ScreenGrade captured at launch.
- **Quit** restores that calibration and closes the app.

Nothing leaves your Mac. ScreenGrade sends no display data, presets, or personal data anywhere, and it works fully offline.

For the most consistent results, turn off True Tone and Night Shift in **System Settings > Displays**. HDR content, protected video, automatic brightness, and external displays can change how a look appears.

### Updating

Quit ScreenGrade from its menu-bar icon first, so it restores your display calibration. Then download the zip again and drag the new `ScreenGrade.app` into Applications, choosing **Replace**. You may have to repeat steps 3 to 5 for the new copy.

### Uninstalling

Quit ScreenGrade from its menu-bar icon — that restores your display calibration — then drag `ScreenGrade.app` from Applications to the Trash. It leaves nothing else behind except one small preference it already restored on quit.

### If something looks wrong

- **The colors are stuck after a crash.** Open ScreenGrade again and click **Neutral**, or log out and back in. macOS resets display gamma on logout.
- **Black-and-white looks change the whole system.** Mono presets use the system Accessibility color filter. ScreenGrade records your previous setting and restores it when you clear the grade or quit — including on the next launch if it was killed before it could clean up.
- **You can't find "Open Anyway".** It appears in **System Settings > Privacy & Security** only for a while after a blocked launch. Try opening the app again first, then look.

---

# For developers

ScreenGrade is a Swift Package Manager project with no external dependencies. The `.zip` at the repository root is a convenience for people without a toolchain; the source is the real artifact.

### Build and install from source

```sh
xcode-select --install # only when the Command Line Tools are missing
git clone https://github.com/RavitejaKarra24/ScreenGrade.git
cd ScreenGrade
./install.sh
```

`install.sh` verifies the free Swift toolchain, builds a release app, validates its bundle and ad-hoc signature, stops an older ScreenGrade copy, installs it at `~/Applications/ScreenGrade.app`, removes quarantine only from that locally built app, verifies it again, and launches it. It never uses `sudo` or disables Gatekeeper. A locally built app skips the Gatekeeper prompts above entirely, because it was never downloaded.

```sh
# Update
git pull --ff-only
./install.sh

# Uninstall (also restores the display calibration by asking the app to quit)
pkill -x ScreenGrade 2>/dev/null || true
rm -rf "$HOME/Applications/ScreenGrade.app"
```

A substantially changed rebuild can cause macOS to request a protected permission again; this is controlled by macOS and cannot be silently granted by an installer.

### Everyday commands

```sh
# Run non-display-changing domain checks
swift run ScreenGradeSelfTests

# Build and validate the distributable app bundle
./scripts/build-app.sh
open "dist/ScreenGrade.app"

# Rebuild the downloadable ScreenGrade.zip after a release-worthy change
./scripts/package-zip.sh
```

`package-zip.sh` archives with `ditto`, not `zip`, so the ad-hoc code signature survives; it then unpacks the result to a temporary directory and re-verifies the signature before treating the archive as good. Commit the regenerated `ScreenGrade.zip` alongside the change, and bump `CFBundleShortVersionString` in `Resources/Info.plist` when you do.

### Layout

- `Sources/ScreenGrade/` — app lifecycle, menu-bar controller, and SwiftUI panel
- `Sources/ScreenGradeCore/` — presets, curve generation, display integration, and grayscale behavior
- `Sources/ScreenGradeSelfTests/` — domain checks that never touch the display
- `Resources/Info.plist` — stable bundle identity and menu-bar app configuration
- `scripts/build-app.sh` — builds, packages, ad-hoc signs, and validates `dist/ScreenGrade.app`
- `scripts/package-zip.sh` — produces the committed `ScreenGrade.zip` from that bundle
- `install.sh` — the supported source-install flow into `~/Applications`

### Distribution model

ScreenGrade is ad-hoc signed and unnotarized. That is a deliberate trade: it costs nothing to publish, and the price is the one-time Gatekeeper detour in [Install and use](#install-and-use). The alternative is a paid Apple Developer membership, a Developer ID certificate, and a notarization step in the build — worth it once the security prompt starts costing real users, but not before.

Please don't add notarization steps to `scripts/` as a contribution; they cannot run without that membership and would break the build for everyone else.

### How the grading works

Color looks use Core Graphics per-channel gamma tables. Black-and-white presets enable grayscale and layer a mono film curve on top; Paper Print adds a warm paper cast and Silver Screen a cool silver cast.

ScreenGrade can change output level, gamma, contrast and its pivot, per-channel gamma and contrast, per-channel black lift, three-way shadow/midtone/highlight tinting, white balance, and grayscale. It is not a full 3D LUT and cannot control saturation or hue directly — the Signature looks build their palettes the way film stocks do, by letting the red, green, and blue curves diverge.

Mono looks temporarily change the system-wide Accessibility color filter (a `com.apple.mediaaccessibility` preference) and restore its prior setting when the grade is cleared or the app quits. That setting persists across reboots, so ScreenGrade records the previous value before changing it and puts it back on the next launch if it is ever killed before it can clean up.

### Presets

The panel groups 37 presets by purpose:

- **Essentials:** Neutral, Natural Punch, Crisp, Deep Contrast, Open Air, Soft Clarity, Bright Room, Evening, Dim, and Deep Dim
- **Signature:** Blockbuster, Bleach Bypass, Faded Film, Cross Process, Chrome, Three-Strip, Moonlight, Ember, Vintage Reel, and Nordic
- **Cinema:** Cinema Neutral, Warm Print, Cool Print, Matte, Dense Print, Golden Hour, Blue Hour, Velvet Night, and Sunwash
- **Video Correction:** Low-Light Lift, Washed-Out Fix, and Shadow Detail
- **Black & White:** Mono, Noir, Silver Screen, Paper Print, and High Key

Essentials and Video Correction stay close to the panel's calibrated white point, because their job is accuracy. Signature and Cinema looks are free to take a position.

### Limitations

The looks are tuned for the M4 MacBook Air's P3 Liquid Retina IPS display and intentionally preserve its native white point and near-black detail rather than simulate OLED black levels. They may look different on other panels. Only the main display is graded; resetting or quitting restores the calibration captured when ScreenGrade launched.
