# Nightwave 8.2.1 PC · source audit

The baseline was upstream revision `0c90f96`. The repository contained a ZIP with 722 menu scripts. This review covered the full script tree with automated checks and focused manual review on startup, rendering, navigation, input, layout, persistence and packaging.

## Findings and fixes

| Area | Finding | Change |
|---|---|---|
| Motion | The four looks forced smooth animation even when the user disabled it. Some color and hint effects also kept moving. | Layout controls motion across looks. Two paused dashboard frames five seconds apart produced identical HUD commands. |
| Custom pictures | A separate placement calculation omitted the 1.12 zoom factor and used the previous opening offset. | The renderer now supplies its actual coordinates, opacity and size to the picture callback. |
| Scaling | The old bottom clamp assumed only 160 layout units. Tall menus could move controls off screen. | Reserve the page height, header art, banner and text entry space. Fit the panel within the viewport. |
| Defaults | Resetting layout enabled every switch, including blur, which defaults to off. | Reset from each row's declared default. |
| Text | Ellipsis cuts worked in bytes and could split a multibyte character. Long help tokens could exceed panel width. | Cut labels at character boundaries and fit help lines to the available space. |
| Identity | The engine reported 8.1 while the UI reported 8.2.1. | Nightwave identifies the fork in the UI, About and log. Preserve legacy storage keys, row IDs and credits. |
| Compatibility | The strict validator flagged a new signature check using a library absent from VISE. | Validate stored signatures with a printable ASCII pattern and length limit. |
| Optional files | The source references optional picture and music list modules absent from a clean install. | Keep the existing protected imports and empty-list behavior. The offline test boots without either file. |

## Verification

- All **725 menu Luau files** compiled using the official Luau CLI at revision `658989e`. The upstream archive's 116 separate VISE example and library scripts compiled separately. The SDK type declaration was excluded.
- The bundled VISE validator for build 1.0.2.1 passed on the baseline and passed in strict mode on Nightwave with **1,748 native names checked, zero errors and zero warnings**. The final machine-readable result is in [validation.json](https://github.com/ll2Rawll/Nightwave/blob/main/validation.json).
- All **16 sections** initialized in the offline adapter and registered 1,908 rows, including separators and information. The test stepped through all 18 home tiles and resolved each destination. It exercised keyboard and simulated pad input, pinning and removing favorites, session history, wraparound, settings navigation, saving and reloading, malformed preferences, layout reset and legacy look migration.
- Tested the dashboard bounds at 1280×720, 1920×1080, 2560×1440, 3840×2160 and 3440×1440, each at 80%, 100% and 150% with left, center and right anchors. Rendered the five new palettes, compact mode and the four existing looks.
- The [30-second trailer](https://ll2rawll.github.io/Nightwave/#trailer) features a separate capture of the directory, vehicles, weather, settings, palettes and shortcuts. The illustrated backdrop and original soundtrack are presentation elements.
- The original 15-second demo replays 360 frames from the same Luau code with simulated key presses. The adapter uses the included Barlow font in place of the system font and omits the missing-host banner. The video contains no game footage or audio.

## Limits and follow-up

This is an offline functional review. The game, VISE binaries and installers were never executed. Only the scripts, art, fonts, notices and documentation are in the download. Gameplay callbacks, live controller detection, custom picture decoding, real frame budgets and save behavior still require testing on a compatible PC. Back up saves first. Check any custom key bindings before using the new directory. Space or Square now pins tiles there. Compact mode retains the original behavior.

## Reproduce

Use the Luau CLI and Python 3.10+ with Pillow. The preview also requires FFmpeg with H.264 support. Run from the repository root.

```sh
find scripts -name '*.luau' -print0 | xargs -0 luau-compile --null
python3 tools/check.py
sh tools/preview.sh
python3 tools/package.py
```

Set the `LUAU` environment variable if the CLI is outside PATH. For the additional host check, run `python3 /path/to/VISE/tools/validate-luau-scripts.py scripts --strict --json` with the profiles and SDK from the upstream archive.
