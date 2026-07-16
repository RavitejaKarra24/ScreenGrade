# ScreenGrade

ScreenGrade is a local macOS menu-bar utility that applies preset RGB transfer
curves to the main display. It starts in Neutral on every launch and restores
the captured display calibration when reset or quit.

## Build and run

```sh
./scripts/build-app.sh
open .build/release/ScreenGrade.app
```

The build is ad-hoc signed for local use. ScreenGrade appears only in the menu
bar; it does not create a Dock icon.

Run the non-display-changing automated checks with:

```sh
swift run ScreenGradeSelfTests
```

## Presets

The menu groups 19 presets by purpose:

- Essentials: Neutral, Natural Punch, Soft, Dim, and Deep Dim
- Video Correction: Brighten Dark Video, Washed-Out Fix, and Deep Blacks
- Cinema: Cinema Neutral, Warm Cinema, Teal & Amber, Golden Hour, and Vintage Fade
- Comfort: Reading Paper, Late Night, and Candlelight
- Stylized: Cool Steel, Moonlight, and Rose Tint

This uses public Core Graphics per-channel gamma tables. It can alter output
level, contrast, gamma, and white balance, but it is not a full 3D LUT and does
not independently control saturation or hue. HDR, protected video, True Tone,
Night Shift, and automatic brightness can affect the visible result.
