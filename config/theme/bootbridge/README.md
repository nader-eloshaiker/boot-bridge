# Boot Bridge theme for rEFInd

A dark, plain theme: the Boot Bridge logo at the top, the systems rEFInd finds as large icons, and three tools
(reboot, shut down, firmware setup) as small line icons. rEFInd's automatic scan stays on, so any system it
finds (Linux, Windows, BSD) gets its usual icon.

![Mock-up of the theme](../../../docs/assets/screenshots/refind-bootbridge-mockup.png)

## Install

1. Copy this folder to `\EFI\BOOT\themes\bootbridge\` on the boot device, next to rEFInd.
2. In `refind.conf`, remove `textonly` and add `include themes/bootbridge/theme.conf`.

`config/refind.conf` in this repo already does step 2.

## Files

| File | What |
|---|---|
| `theme.conf` | The rEFInd lines for the theme |
| `banner.png` | 600 × 130 logo; rEFInd fills the screen with its top-left colour |
| `selection_big.png`, `selection_small.png` | The highlight behind the selected entry |
| `icons/` | Reboot, shut-down and firmware icons; all other icons come from rEFInd |
| `src/` | SVG sources, the letter shapes (`font.js`) and the logo (`mark.js`); `make-theme.sh` rebuilds the PNGs |

The lettering is drawn as simple strokes in `font.js`, not set in a font, so the theme has no font licence.

Colours: background `#0f141b`, bridge `#7aa2f7`, power symbol `#f5a524`, text `#e6edf3`.

Licence: GPL-3.0-or-later, like the rest of the project.
