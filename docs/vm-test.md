# Test the image in a virtual machine

`scripts/build/test-image-qemu.sh` starts `bootbridge.img` in a virtual machine and saves screenshots of the
boot menu. Use it after you change the theme, `refind.conf` or `local.conf`, before you write the image to a USB
stick. It needs only Docker, and it does not touch a real disk.

> **Caution:** This test does not prove that Boot Bridge works on your NAS. The virtual machine uses QEMU's
> UEFI firmware (OVMF), not the QNAP firmware. OVMF has its own SATA driver, so the test does not show that the
> EDK2 drivers work. Only a start on the NAS can show this. Boot Bridge is tested on a TS-877 only, and there is
> no warranty.

## What the test makes

The virtual machine has these devices:

| Device | Contents |
|---|---|
| USB stick | A copy of `bootbridge.img`. The copy gets `timeout 0` at the end of `local.conf`, so the menu waits for a key. |
| SATA disk 1 | One ESP with the label `OMV_EFI`, and no badge file |
| SATA disk 2 | One ESP with the label `STANDBY_EFI`, and the standby badge as `/.VolumeBadge.png` |

Each ESP holds a stand-in boot loader at `\EFI\debian\grubx64.efi`. It is a copy of rEFInd from the image. rEFInd
shows it with the Debian icon. Do not select it in the test: it starts a second, unconfigured rEFInd, not Linux.

## Run the test

1. Build the image:

   ```sh
   scripts/build/make-image.sh
   ```

2. Start the test:

   ```sh
   scripts/build/test-image-qemu.sh
   ```

3. Open the screenshots in `scripts/build/out/qemu/`. The name of each file gives the time of the screenshot, in
   seconds after the start (for example `menu-21.png`).

The test takes about one minute. The first run also downloads QEMU and OVMF into the container.

### Options

Set these environment variables before the command:

| Variable | Use |
|---|---|
| `SHOTS="12 21 30"` | The times of the screenshots, in seconds after the start. On a slow computer, use later times. |
| `LOCAL=FILE` | Add the lines of `FILE` to `local.conf`. Use it to test your own settings. |
| `CONF=FILE` | Use `FILE` in place of `refind.conf`. |
| `NVME=1` | Put the standby disk on an NVMe controller behind a PCIe switch, as on a QNAP QM2 card. The virtual firmware has its own NVMe driver. Thus this shows that the image works with an NVMe disk, not that the NVMe driver of the image works. |

Example: test a different default system.

```sh
printf 'default_selection "STANDBY_EFI"\n' > /tmp/sel.conf
LOCAL=/tmp/sel.conf scripts/build/test-image-qemu.sh
```

You can also give the path of a different image as the first argument.

## The expected result

The screenshot must show:

- The Boot Bridge logo, and under it the legend: NORMAL, STANDBY, BACKUP.
- Two Debian icons. The first has the green play badge (normal). The second has the amber pause badge (standby).
- Three tools: restart, shut down and firmware setup. There must be no other tools.
- The menu text of the selected system, for example `Boot EFI\debian\grubx64.efi from OMV_EFI`.

![The expected screen](assets/screenshots/refind-bootbridge-qemu.png)

## Results

### 2026-12-11: the image and the duplicate tools

Image: built by `make-image.sh` with rEFInd 0.14.2-2.1 from Debian. The drivers are byte-identical to the drivers
tested on the TS-877.

| Test | Result |
|---|---|
| The image as built | Correct. The screen is pixel-identical to the screenshot above. |
| `LOCAL` with `default_selection "STANDBY_EFI"` | Correct. rEFInd selects the standby system. The label of the ESP is sufficient. |
| An earlier image with `showtools reboot,shutdown,firmware` | Wrong. The tools row showed 7 icons: our 3 tools, and then about, shut down, restart and firmware again. |
| `showtools shutdown` (one tool only) | Wrong. The tools row showed shut down, and then about, shut down, restart and firmware. |

**The cause of the duplicate tools.** The rEFInd binary of Debian does not clear its default list of 12 tools
when it reads `showtools`. The names in `showtools` replace only the first places of the list. The other
defaults stay. Most defaults are not shown, because their programs are not on the stick (for example the shell
and the memory test). The defaults "about", "shut down", "restart" and "firmware" need no program, so they show.

The same duplicate tools showed on the TS-877 in the earlier tests (text mode). Thus the cause is rEFInd, not the
virtual machine.

**The fix.** `config/refind.conf` fills all 12 places: the 3 tools, and then 9 times `csr_rotate`. `csr_rotate`
shows only on Apple Macs that have `csr_values` set, so it never shows on a NAS. After the fix, the tools row
shows the 3 tools only.

> **Note:** If you add or remove a tool in `showtools`, keep 12 names in the line. Fill the free places with
> `csr_rotate`. Then run this test again.

## Limits of the test

- The firmware is OVMF, not the QNAP firmware. A QNAP firmware can behave differently (for example the screen
  resolution, the boot order, or which USB device it starts).
- OVMF can read SATA disks without help. The test does not show that the EDK2 drivers work.
- The stand-in loader is not GRUB. The test does not start Linux.
- The test has no QNAP boot module.
