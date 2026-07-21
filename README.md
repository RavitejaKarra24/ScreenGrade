# ScreenGrade

ScreenGrade is a local macOS menu-bar utility that applies preset RGB transfer
curves to the main display. It starts in Neutral on every launch and restores
the captured display calibration when reset or quit.

Click the menu-bar icon to open a compact grade panel: looks are grouped by
purpose, each with a tone-strip preview of its shadow → highlight character.
While a grade is active, the status item shows the look name next to the icon.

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

The panel groups 17 presets by purpose:

- Essentials: Neutral, Natural Punch, Soft, Dim, and Deep Dim
- Video Correction: Brighten Dark Video, Washed-Out Fix, and Deep Blacks
- Cinema: Cinema Neutral, Warm Print, Cool Print, Matte, and Dense Print
- Black & White: Mono, Noir, Silver Screen, and Paper Print

Color looks use public Core Graphics per-channel gamma tables. Black & white
presets enable true grayscale via Accessibility Color Filters plus a Core Image
overlay fallback, then apply a mono film curve on top — Paper Print adds a warm
paper/sepia tint, Silver Screen a cool silver cast.

This can alter output level, contrast, gamma, white balance, and grayscale, but
it is not a full 3D LUT and does not independently control saturation or hue for
color looks. HDR, protected video, True Tone, Night Shift, and automatic
brightness can affect the visible result. Grayscale is cleared on Neutral/reset
and when quitting.
