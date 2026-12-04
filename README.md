# ScreenGrade

ScreenGrade is a macOS menu-bar utility that changes how your main display looks — a bit more contrast, a dimmer evening screen, a film look, or black & white — and always gives you an obvious way back to your screen's own colours.

It appears only in the menu bar—there is no Dock icon or main window.

- **Just want to use it?** Read [Install and use](#install-and-use).
- **Want to read or change the code?** Read [For developers](#for-developers).

Requirements: macOS 15 or later, on an Apple silicon or Intel Mac.

---

# Install and use

This section is for everyone. You do not need Xcode, a developer account, or the Terminal.

ScreenGrade is ad-hoc signed and not notarized by Apple, because notarization requires a paid Apple Developer membership. On macOS, downloaded unnotarized apps are blocked by Gatekeeper until you explicitly allow them in System Settings. Steps 3 to 5 below walk through that allowance flow.

### 1. Download

Download **[ScreenGrade.zip](https://github.com/RavitejaKarra24/ScreenGrade/raw/main/ScreenGrade.zip)** from this repository, then double-click it in your Downloads folder to unzip it.

### 2. Move it to Applications

Drag `ScreenGrade.app` into your **Applications** folder.

### 3. Open it, and let macOS block the first launch

Double-click `ScreenGrade.app`. macOS shows a message like *"Apple could not verify 'ScreenGrade' is free of malware that may harm your Mac or compromise your privacy."*

Click **Done**.

### 4. Allow it in System Settings

Open **System Settings > Privacy & Security**, scroll down to the **Security** section, and next to *"ScreenGrade" was blocked to protect your Mac* click **Open Anyway**. Confirm with Touch ID or your password.

### 5. Open it again

Double-click `ScreenGrade.app` once more and click **Open Anyway** in the final dialog. It launches normally from then on unless you replace the app with a new downloaded copy.

The **ScreenGrade icon appears in your menu bar**, at the top-right of the screen. There is no window and no Dock icon; that icon is the whole app.

### 6. Use it

Click the menu-bar icon to open the panel, then click a look to apply it.

- **Strength** scales the selected look from 0% to 100% — including the grayscale intensity of Black & White looks. Setting Strength to 0% releases the display cleanly without forgetting your selected look. ScreenGrade remembers the strength for each look.
- **Hold to Compare** shows your screen's own colours while you hold it (or press Space/Return when focused with the keyboard to toggle comparing).
- **Pause** (or **1 Hour**) shows your screen's own colours without forgetting your look. A timed pause checks the wall clock on wake so it does not linger past its end time.
- **Turn Off** goes back to your screen's own colours.
- **Favourites** sit at the top of the panel. Click a card's star, or right-click a card, to add or remove one.
- **Settings (gear icon)** in the panel footer — or **right-click the menu-bar icon** — gives you Launch at Login, quick Favourites (even while a look is active), manual Color Filters recovery, version info, and Quit.
- **Quit** restores the display calibration ScreenGrade owns and closes the app.

ScreenGrade remembers your last look and brings it back the next time it opens. If the menu-bar icon is hidden (for example behind the notch or a menu-bar manager), open ScreenGrade again from Finder or Spotlight and it opens in a floating panel instead.

The menu-bar icon tells you what's happening: a dot means a look is active, a pause symbol means paused, and a warning triangle means something needs your attention — for example another app changed your screen colours, a display rejected a write, or a restore could not be confirmed.

Nothing leaves your Mac. ScreenGrade sends no display data, presets, or personal data anywhere, and it works fully offline.

For the most consistent results, turn off True Tone and Night Shift in **System Settings > Displays**. HDR content, protected video, automatic brightness, and external displays can change how a look appears.

### Updating

Quit ScreenGrade from its menu-bar icon first. Then download the zip again and drag the new `ScreenGrade.app` into Applications, choosing **Replace**. You may have to repeat steps 3 to 5 for the new downloaded copy.

### Uninstalling

Turn off **Launch at Login** first (if enabled), quit ScreenGrade from its menu-bar icon, then drag `ScreenGrade.app` from Applications to the Trash. It leaves behind only its own small preferences file (your last look, strengths, and favourites) and a lock/recovery directory in `~/Library/Application Support/ScreenGrade`; you can delete both.

### If something looks wrong

- **The colours look wrong after a crash or force quit.** macOS normally releases per-process gamma adjustments when an app exits, though driver behavior varies across displays and OS versions. If colours still look off, open **System Settings > Displays** and re-select your display's colour profile, or log out and back in.
- **The screen is stuck in black & white.** Black & white looks switch on the macOS Color Filter, which persists across restarts until turned off. ScreenGrade writes an atomic recovery record before enabling it, restores it when you leave the look or quit (verifying read-back), and retries recovery on the next launch if it was killed. If macOS refuses or the filter API is unavailable, ScreenGrade keeps the recovery notice visible and points you to **System Settings > Accessibility > Display > Color Filters** to turn it off manually.
- **Black & white changes every screen.** That's how the macOS Color Filter works. Colour tone curves change only the main display.
- **"Another app changed your screen colours."** Apps like f.lux, Lunar, BetterDisplay, and MonitorControl also adjust screen colours. ScreenGrade checks ownership before restoring so it avoids overwriting a newer calibration from another tool, steps back (and turns off its own grayscale filter if active), and lets you choose **Re-apply** or **Turn Off**.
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

`install.sh` acquires a per-user install lock, verifies the free Swift toolchain, builds a release app, stages and validates the new bundle and its ad-hoc signature in a unique staging directory, asks only the current user's running `ScreenGrade.app` process to quit and waits up to 10 seconds for it, swaps the new copy in while keeping a unique backup, verifies the installed copy in place (rolling back automatically if verification fails), removes quarantine only from that locally built app, and requests macOS to launch it. It never uses `sudo` or disables Gatekeeper. A locally built app skips the Gatekeeper download prompts because it was never downloaded.

```sh
# Update
git pull --ff-only
./install.sh

# Uninstall (ScreenGrade handles SIGTERM like Quit: it restores owned display
# state and switches off any black & white filter it turned on).
# Also remove ScreenGrade from System Settings > General > Login Items if enabled.
pkill -u "$(id -u)" -x ScreenGrade 2>/dev/null || true
for _ in $(seq 1 50); do
  pgrep -u "$(id -u)" -x ScreenGrade >/dev/null || break
  sleep 0.2
done
rm -rf "$HOME/Applications/ScreenGrade.app"
```

A substantially changed rebuild can cause macOS to request a protected permission again; this is controlled by macOS and cannot be silently granted by an installer.

### Everyday commands

```sh
# Run non-display-changing domain & session self-tests
swift run ScreenGradeSelfTests

# Build and validate the local app bundle
./scripts/build-app.sh
open "dist/ScreenGrade.app"

# Rebuild the universal (arm64 + x86_64) downloadable ScreenGrade.zip
./scripts/package-zip.sh
```

`package-zip.sh` builds a universal (`arm64` + `x86_64`) release bundle, archives with `ditto` so the ad-hoc code signature survives, unpacks into a scratch directory on the same volume, verifies `Info.plist`, code signature, both CPU slices, and version parity against `Resources/Info.plist`, and only then atomically replaces `ScreenGrade.zip`. `build-app.sh` stamps `CFBundleVersion` with the commit count (or `BUILD_NUMBER` if set) and records the source revision, shown in the popover settings menu and the right-click menu.

The app target deliberately avoids SwiftUI's `@State`, `@Environment`, and `#Preview`: those are macros implemented in Xcode's SwiftUI plugin, which the Command Line Tools do not ship, and using them breaks the no-Xcode build. Panel session state lives on `GradeSession` and per-card hover state lives in `PopoverHoverState`. CI builds with the Command Line Tools to keep that promise honest.

### Layout

- `Sources/ScreenGrade/` — app lifecycle, single-instance lock, menu-bar controller, fallback panel, and SwiftUI popover
- `Sources/ScreenGradeCore/` — presets, curve generation, display controller, grayscale backends, and `GradeSession`
- `Sources/ScreenGradeSelfTests/` — domain and session checks that never touch the real display
- `Resources/Info.plist` — stable bundle identity and menu-bar app configuration
- `scripts/build-app.sh` — builds (`--product ScreenGrade`, optional `--universal`), ad-hoc signs, verifies, and atomically updates `dist/ScreenGrade.app`
- `scripts/package-zip.sh` — builds and verifies the universal `ScreenGrade.zip`
- `install.sh` — the supported source-install flow into `~/Applications`

### Distribution model

ScreenGrade is ad-hoc signed and unnotarized. That is a deliberate trade: it costs nothing to publish, and the price is the Gatekeeper allowance flow in [Install and use](#install-and-use). The alternative is a paid Apple Developer membership, a Developer ID certificate, and a notarization step in the build — worth it once the security prompt starts costing real users, but not before.

Please don't add notarization steps to `scripts/` as a contribution; they cannot run without that membership and would break the build for everyone else.

### How the grading works

Color looks use Core Graphics per-channel gamma tables. Black & white presets switch on the macOS grayscale Color Filter (scaling grayscale intensity with Strength) and shape it with their own tone curve; Mono, Noir, Silver Screen, Paper Print, and High Key differ in tone (contrast, black level, highlight roll-off). Paper Print's and Silver Screen's curves are also slightly warm and cool, but whether that tint survives the grayscale filter depends on where macOS applies the filter, so treat it as a bonus, not a promise.

`DisplayColorController` separates user intent (`selection`, `strength`, `isPaused`), gamma ownership (`unowned`, `ownedVerified`, `ownedUnverified`, `uncertain`), grayscale ownership, and display status. After committed writes it reads the table back and confirms the display moved toward the target; if read-back fails it reports verification pending rather than claiming success, and if a transient read error occurs during monitoring it preserves its last written table and baseline so recovery never double-grades. Before restoring on Off, Pause, display switch, or Quit, it checks whether the live table still matches what ScreenGrade wrote so it avoids overwriting newer calibrations from other utilities. Confirmed ColorSync profile changes rebase the baseline cleanly, while external changes are challenged once and then yielded to (releasing owned grayscale as well). ScreenGrade never calls `CGDisplayRestoreColorSyncSettings()`, which resets every display and can leave a screen black with some ICC profiles.

ScreenGrade can change output level, gamma, contrast and its pivot, per-channel gamma and contrast, per-channel black lift, three-way shadow/midtone/highlight tinting, white balance, and grayscale, at any strength from 0 to 100%. Parameters outside the engine's designed range (including degenerate zero-output tables or pivots outside `0.05...0.95`) are refused, and generated curves preserve monotonicity wherever the input baseline rises. It is not a full 3D LUT and cannot control saturation or hue directly — the Film looks build their palettes the way film stocks do, by letting the red, green, and blue curves diverge.

Black & white looks temporarily change the system-wide Accessibility Color Filter (a `com.apple.mediaaccessibility` preference). Before writing, ScreenGrade atomically saves a recovery record capturing both the previous setting and the exact state it applied (enabled, type, and intensity). On disable, quit, SIGTERM, or crash recovery on next launch, it restores the prior state only if the system filter still matches what ScreenGrade wrote, and retains the recovery record until restoration is verified or a newer user choice is confirmed. The first time you pick a black & white look, the panel explains this and asks first.

### Presets

The panel groups 32 looks (plus Off) by purpose, with your Favourites on top:

- **Everyday:** Natural Punch, Crisp, Washed-Out Fix, Deep Contrast, Soft Clarity, Bright Room, and Low-Light Lift
- **Night:** Evening, Dim, Deep Dim, Ember, and Moonlight
- **Film Looks:** Blockbuster, Bleach Bypass, Faded Film, Cross Process, Chrome, Three-Strip, Vintage Reel, and Nordic
- **Cinema Tones:** Warm Print, Cool Print, Dense Print, Matte, Blue Hour, Velvet Night, and Sunwash
- **Black & White:** Mono, Noir, Silver Screen, Paper Print, and High Key

Everyday looks stay close to the panel's calibrated white point, because their job is accuracy. The other groups are free to take a position.

The self-tests keep the catalogue meaningful: every look must differ from Off, and from every other look, by at least three 8-bit steps somewhere on the curve. Open Air, Shadow Detail, Cinema Neutral, and Golden Hour were removed because they were near-copies of Soft Clarity, Natural Punch, Crisp, and Warm Print; saved preferences referencing those legacy names automatically migrate on load.

### Limitations

The looks are tuned for the M4 MacBook Air's P3 Liquid Retina IPS display and intentionally preserve its native white point and near-black detail rather than simulate OLED black levels. They may look different on other panels. Only the main display gets colour tone curves (black & white affects every display, because the macOS Color Filter is system-wide); the panel footer names the display and current scope honestly.
