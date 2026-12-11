# Boot Bridge theme for rEFInd

The Boot Bridge theme is dark and plain. It shows:

- The Boot Bridge logo at the top, and under it a legend of the badges.
- A large icon for each system that rEFInd finds. rEFInd selects the icon (Linux, Windows, BSD and others).
- Three tools as small line icons: restart, shut down and firmware setup.

Each system icon has a small badge at its lower right:

| Badge | Meaning | What sets it |
|---|---|---|
| Green play symbol | Normal system | Nothing. A system without a badge file gets this badge. |
| Amber pause symbol | Standby copy of a different system | The OpenMediaVault standby plugin, or `bootbridge-tag standby` |
| Blue clock arrow | Backup or older copy | `bootbridge-tag backup` |

rEFInd reads the badge from the file `/.VolumeBadge.png` in the EFI partition of the system. rEFInd cannot find
the role of a system. Thus the system itself writes this file (see `scripts/bootbridge-tag` and
`docs/install.md`).

![The theme in a virtual machine](../../../docs/assets/screenshots/refind-bootbridge-qemu.png)

## Install

The Boot Bridge image already contains the theme. To put the theme on a different rEFInd boot device:

1. Copy this folder to `\EFI\BOOT\themes\bootbridge\` on the boot device, next to rEFInd.
2. In `refind.conf`, remove the line `textonly`.
3. In `refind.conf`, add the line `include themes/bootbridge/theme.conf`.

## Files

| File | Contents |
|---|---|
| `theme.conf` | The rEFInd settings for the theme |
| `banner.png` | The logo and the badge legend (640 × 180). rEFInd fills the rest of the screen with the colour of its top-left pixel. |
| `selection_big.png`, `selection_small.png` | The highlight behind the selected entry |
| `icons/` | The restart, shut-down and firmware icons, and `vol_*.png` (the default "normal" badge). All other icons come from rEFInd. |
| `badges/` | The three badges (32 × 32). `bootbridge-tag` and the standby plugin copy one of them to `/.VolumeBadge.png`. |
| `src/` | The SVG sources, the letter shapes (`font.js`) and the logo (`mark.js`). `make-theme.sh` makes the PNG files again. |

The letters are simple lines in `font.js`, not a font. Thus the theme needs no font licence.

Colours: background `#0f141b`, bridge `#7aa2f7`, power symbol `#f5a524`, text `#e6edf3`. Badges: normal
`#9ece6a`, standby `#f5a524`, backup `#7aa2f7`.

Licence: GPL-3.0-or-later, the same as the rest of the project.
