# ScreenGrade

ScreenGrade is a macOS menu-bar utility that changes how your main display looks — a bit more contrast, a dimmer evening screen, a film look, or black & white — and always gives you an obvious way back to your screen's own colours.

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

Click the menu-bar icon to open the panel, then click a look to apply it.

- **Strength** turns the selected look down from 100% when it's a bit too much. ScreenGrade remembers the strength for each look.
- **Hold to Compare** shows your screen's own colours for as long as you hold it.
- **Pause** (or **1 Hour**) shows your screen's own colours without forgetting your look.
- **Turn Off** goes back to your screen's own colours.
- **Favourites** sit at the top of the panel. Hover a look and click its star, or right-click it, to add or remove one.
- **Right-click the menu-bar icon** for a quick menu: pause, turn off, your favourites, Launch at Login, and Quit.
- **Quit** hands your screen back to macOS.

ScreenGrade remembers your last look and brings it back the next time it opens. If the menu-bar icon is hidden (for example behind the notch), open ScreenGrade again from Finder or Spotlight to show the panel.

The menu-bar icon tells you what's happening: a dot means a look is on, a pause symbol means paused, and a warning triangle means something needs your attention — for example another app changed your screen colours. ScreenGrade checks that its look is really on the screen, and steps back rather than fighting other apps.

Nothing leaves your Mac. ScreenGrade sends no display data, presets, or personal data anywhere, and it works fully offline.

For the most consistent results, turn off True Tone and Night Shift in **System Settings > Displays**. HDR content, protected video, automatic brightness, and external displays can change how a look appears.

### Updating

Quit ScreenGrade from its menu-bar icon first. Then download the zip again and drag the new `ScreenGrade.app` into Applications, choosing **Replace**. You may have to repeat steps 3 to 5 for the new copy.

### Uninstalling

Quit ScreenGrade from its menu-bar icon, then drag `ScreenGrade.app` from Applications to the Trash. It leaves behind only its own small preferences file (your last look, strengths, and favourites) and an empty lock file in `~/Library/Application Support/ScreenGrade`; you can delete both.

### If something looks wrong

- **The colours look wrong after a crash.** macOS takes back a colour look as soon as ScreenGrade stops running, so colour looks can't get stuck. If something still looks off, open **System Settings > Displays** and re-select your display's colour profile, or log out and back in.
- **The screen is stuck in black & white.** Black & white looks switch on the macOS Color Filter, which stays on until something turns it off. ScreenGrade turns it off when you leave the look or quit, and again the next time it opens if it was ever force-quit. To fix it by hand: **System Settings > Accessibility > Display > Color Filters**, then turn Color Filters off.
- **Black & white changes every screen.** That's how the macOS Color Filter works. Colour looks change only the main display.
- **"Another app changed your screen colours."** Apps like f.lux, Lunar, BetterDisplay, and MonitorControl also adjust screen colours. ScreenGrade notices, steps back, and lets you choose: **Re-apply** or **Turn Off**.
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

`install.sh` verifies the free Swift toolchain, builds a release app, stages and validates the new bundle and its ad-hoc signature, asks a running ScreenGrade to quit and waits for it, only then swaps the new copy in (keeping the old one if the swap fails), installs it at `~/Applications/ScreenGrade.app`, removes quarantine only from that locally built app, verifies it again, and launches it. It never uses `sudo` or disables Gatekeeper. A locally built app skips the Gatekeeper prompts above entirely, because it was never downloaded.

```sh
# Update
git pull --ff-only
./install.sh

# Uninstall (ScreenGrade handles SIGTERM like Quit: it hands the display back
# and switches off any black & white filter it turned on)
pkill -x ScreenGrade 2>/dev/null || true
while pgrep -x ScreenGrade >/dev/null; do sleep 0.2; done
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

`package-zip.sh` archives with `ditto`, not `zip`, so the ad-hoc code signature survives; it builds the new archive in a temporary directory, unpacks and re-verifies it, and only then replaces the old zip. Commit the regenerated `ScreenGrade.zip` alongside the change, and bump `CFBundleShortVersionString` in `Resources/Info.plist` when you do. `build-app.sh` stamps `CFBundleVersion` with the commit count and records the source revision, shown at the bottom of the right-click menu.

The app target deliberately avoids SwiftUI's `@State`, `@Environment`, and `#Preview`: those are macros implemented in Xcode's SwiftUI plugin, which the Command Line Tools do not ship, and using them breaks the no-Xcode build. Keep panel state on `GradeSession`. CI builds once with the Command Line Tools to keep that promise honest.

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

Color looks use Core Graphics per-channel gamma tables. Black & white presets switch on the macOS grayscale Color Filter and shape it with their own tone curve; Mono, Noir, Silver Screen, Paper Print, and High Key differ in tone (contrast, black level, highlight roll-off). Paper Print's and Silver Screen's curves are also slightly warm and cool, but whether that tint survives the grayscale filter depends on where macOS applies the filter, so treat it as a bonus, not a promise.

`DisplayColorController` keeps the selected look, the table ScreenGrade wrote, and what the display really shows separate. After every write it reads the table back. A few seconds after wake, display reconfiguration, or a colour-profile change, and every few seconds while a look is on, it checks again: a reset by macOS is re-applied (at most a few times a minute), a new profile after a system event becomes the new "Off", and a table written by another app is challenged once and then left alone with a visible warning. ScreenGrade never calls `CGDisplayRestoreColorSyncSettings()`, which resets every display and can leave a screen black with some ICC profiles.

ScreenGrade can change output level, gamma, contrast and its pivot, per-channel gamma and contrast, per-channel black lift, three-way shadow/midtone/highlight tinting, white balance, and grayscale, at any strength from 0 to 100%. Parameters outside the engine's designed range are refused, and every generated curve is forced to stay monotonic. It is not a full 3D LUT and cannot control saturation or hue directly — the Signature looks build their palettes the way film stocks do, by letting the red, green, and blue curves diverge.

Black & white looks temporarily change the system-wide Accessibility Color Filter (a `com.apple.mediaaccessibility` preference). That setting persists across reboots, so ScreenGrade records the previous value before changing it, and restores it when the look is cleared, on quit, on SIGTERM, and on the next launch if it was killed. It only restores if the filter still shows *its* grayscale: if you changed Color Filters yourself in the meantime, your choice wins. The first time you pick a black & white look, the panel explains this and asks first.

### Presets

The panel groups 32 looks (plus Off) by purpose, with your Favourites on top:

- **Everyday:** Natural Punch, Crisp, Washed-Out Fix, Deep Contrast, Soft Clarity, Bright Room, and Low-Light Lift
- **Night:** Evening, Dim, Deep Dim, Ember, and Moonlight
- **Film Looks:** Blockbuster, Bleach Bypass, Faded Film, Cross Process, Chrome, Three-Strip, Vintage Reel, and Nordic
- **Cinema Tones:** Warm Print, Cool Print, Dense Print, Matte, Blue Hour, Velvet Night, and Sunwash
- **Black & White:** Mono, Noir, Silver Screen, Paper Print, and High Key

Everyday looks stay close to the panel's calibrated white point, because their job is accuracy. The other groups are free to take a position.

The self-tests keep the catalogue meaningful: every look must differ from Off, and from every other look, by at least three 8-bit steps somewhere on the curve. Open Air, Shadow Detail, Cinema Neutral, and Golden Hour were removed because they were near-copies of Soft Clarity, Natural Punch, Crisp, and Warm Print.

### Limitations

The looks are tuned for the M4 MacBook Air's P3 Liquid Retina IPS display and intentionally preserve its native white point and near-black detail rather than simulate OLED black levels. They may look different on other panels. Only the main display gets colour looks (black & white affects every display, because the macOS Color Filter is system-wide); the panel footer names the display being changed. When ScreenGrade quits, macOS itself takes the colour look away and puts your display's own colours back.
