# Nightwave · 8.2.1 PC

A free PC mod menu with keyboard and controller support. Find all 18 sections in a three-page directory, pin the ones you use, and switch back to the last six you visited. The skyline, water, lettering and tile illustrations are drawn live in Luau.

[**Download the scripts**](https://github.com/ll2Rawll/Nightwave/raw/main/Nightwave-8.2.1-PC.zip) · [Watch the 30-second trailer](https://ll2rawll.github.io/Nightwave/#trailer) · [Audit and test results](https://github.com/ll2Rawll/Nightwave/blob/main/AUDIT.md)

![Nightwave directory in Miami dusk](https://raw.githubusercontent.com/ll2Rawll/Nightwave/main/previews/home.png)

[Visit Nightwave](https://ll2rawll.github.io/Nightwave/) · [Download trailer MP4](https://github.com/ll2Rawll/Nightwave/raw/main/docs/media/nightwave.mp4)

## Install or update

This is a **scripts-only beta** for an existing VISE setup. The upstream release targets game build 1.0.2.1 and VISE 1.1.0. Nightwave has been checked offline. It still needs in-game testing.

1. Close the game. Back up your game saves and current scripts. Some inherited actions modify saved vehicles, outfits, stats or money.
2. Extract the ZIP. In your VISE scripts directory, back up the old `leonida_menu.luau` and `lib/leonida/` outside the scripts directory. Keep your `.data` folder. If you have custom picture or player lists, preserve those separately.
3. Copy the contents of the ZIP's `scripts/` folder into that directory. You should have one `scripts/leonida_menu.luau` and one `scripts/lib/leonida/`. The original internal names keep existing preferences and integrations working.
4. Open with **F9** or **R3 + D-pad Right**. With an existing saved look, choose **Menu Settings → Afterglow → Use Afterglow**.

To roll back, close the game, move the two Nightwave paths out and restore your backups. Keep any previous copy of `pc_info.luau` if your installer populated it. The scripts-only package leaves local hardware information unknown.

## Navigate

| Action | Keyboard | Controller |
|---|---|---|
| Move across the directory | Arrow keys | D-pad |
| Change tab | Q / E | L1 / R1 or LB / RB |
| Pin or unpin a directory tile | Space | Square / X |
| Open or select | Enter | Cross / A |
| Back or close | Backspace | Circle / B |
| Change an option | Left / Right | D-pad Left / Right |

Keep moving past the final row to reach the next six tiles. From the first tile, **Up, Right, Enter** opens Menu Settings. Pins save immediately. Recent sections last for the current session. Inside pages, Square and Space retain their usual alternate actions.

## Make it yours

Open **Menu Settings → Afterglow** to pick Miami dusk, Lagoon, Tangerine, Ultraviolet or Moonlight. Change the scenery, motion speed, focus style, tile colors and perspective lines. Enter a signature of up to 28 printable ASCII characters under the wordmark. Choose **Save settings now** to keep these choices, pictures, layout and hotkeys.

- **Compact** restores one-column navigation and the original home hotkey action.
- **Menu Settings → Size & Position → Animations** freezes motion and color effects across themes. A motion speed of zero pauses Afterglow scenery while navigation stays animated.
- **Menu Settings → Look, Colors & Fonts → Look (GUI)** includes the four original animated looks. Existing custom colors and pictures can override parts of a palette.

| Lagoon | Ultraviolet |
|---|---|
| ![Lagoon and skyline](https://raw.githubusercontent.com/ll2Rawll/Nightwave/main/previews/lagoon.png) | ![Ultraviolet customization](https://raw.githubusercontent.com/ll2Rawll/Nightwave/main/previews/violet.png) |
| [Tangerine](https://raw.githubusercontent.com/ll2Rawll/Nightwave/main/previews/tangerine.png) | [Moonlight](https://raw.githubusercontent.com/ll2Rawll/Nightwave/main/previews/moonlight.png) |

Previews replay the menu's HUD drawing calls offline with Barlow SemiBold. The game, native overlay fonts and frame timing can differ.

## Source and credits

The editable menu lives in `scripts/`. Open `scripts/lib/leonida/` for `dashboard.luau` (navigation), `deck.luau` (directory and context panel), `afterglow.luau` (art and palettes), `ui.luau` (HUD), `core.luau` (engine) and `sections/misc_settings.luau` (preferences).

- Original 8.2.1 release by Glockyespresso, PC port by MurdaMan. Leonida by AlexZero and goodfeelings, first PC port by Tunczzzz.
- [VISE](https://github.com/letilav0/VISE) by letilav0. Clothing data is GPL-3.0-or-later. Kerosene by ACDevkit and contributors is MIT licensed. Original notices are in `licenses/`.
- [GTA VI Landmarks Data](https://map.gtadb.org) by GTADB.ORG and contributors, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Location data is unchanged.
- Barlow and other bundled fonts use the SIL Open Font License. See `scripts/lib/leonida/fonts/`.

Nightwave is an independent modification. It is free and unaffiliated with Rockstar Games or Take-Two Interactive.
