# ScreenGrade

ScreenGrade is a local macOS menu-bar utility that applies preset RGB transfer
curves to the main display. It starts in Neutral on every launch and restores
the captured display calibration when reset or quit.

The included looks are tuned for the M4 MacBook Air’s 500-nit, P3, color-accurate
Liquid Retina IPS display. They favor restrained tonal shaping, preserve the
native white point, and retain near-black detail rather than simulating OLED-black
contrast. Disable True Tone and Night Shift when evaluating a grade.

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

The panel groups 22 presets by purpose:

- Essentials: Neutral, Natural Punch, Open Air, Dim, and Deep Dim
- Video Correction: Low-Light Lift, Washed-Out Fix, and Shadow Detail
- Cinema: Cinema Neutral, Warm Print, Cool Print, Matte, Dense Print, Golden Hour, Blue Hour, Velvet Night, and Sunwash
- Black & White: Mono, Noir, Silver Screen, Paper Print, and High Key

Color looks use public Core Graphics per-channel gamma tables. Black & white
presets enable true grayscale via Accessibility Color Filters plus a Core Image
overlay fallback, then apply a mono film curve on top — Paper Print adds a warm
paper/sepia tint, Silver Screen a cool silver cast.

This can alter output level, contrast, gamma, white balance, and grayscale, but
it is not a full 3D LUT and does not independently control saturation or hue for
color looks. HDR, protected video, True Tone, Night Shift, and automatic
brightness can affect the visible result. Grayscale is cleared on Neutral/reset
and when quitting.
