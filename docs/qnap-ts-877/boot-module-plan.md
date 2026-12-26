# Plan: boot OMV from the M.2 through the QNAP boot module (design B)

> **Warning:** This document describes one machine with one disk layout. The serial numbers, UUIDs and addresses
> are placeholders (for example `<ROOT_UUID>`). Do not copy the commands as they are. There is no warranty. For
> your own NAS, use the [install guide](../install.md).

Status: **approved by the owner on 2026-12-10; steps 0–3 done; step 4 parts 1–3 done, part 4 (M.2 out) cancelled;
step 5 done (CSM still on); steps 6–10 done.** From 2026-12-11 to 2026-12-12, gears booted
from rEFInd on its boot module. Since the evening of 2026-12-11, that was the generic Boot Bridge image (step 7).
**Since 2026-12-12, gears starts from two USB sticks with Boot Bridge, and the boot module holds QTS again (step
8).** The reason: a start from power-off was about 60 seconds slower from the boot module (test 7 of the test
log). For how
gears booted before this plan, see `docs/qnap-ts-877/current-boot-usb-stick.md`. For test details, see
`docs/qnap-ts-877/test-log-2026-12.md`.

After step 5, the project changed to one generic image for all NAS models (`bootbridge.img`, built by
`scripts/build/make-image.sh`). Step 7 put it on gears: the files of the generic image plus a `local.conf`
with these settings:

```
default_selection "OMV_EFI"
dont_scan_files + OMV_EFI:\EFI\BOOT\BOOTX64.EFI,STANDBY_EFI:\EFI\BOOT\BOOTX64.EFI
```

## Goal

- The QNAP boot module (the "DOM") holds only a boot manager and three drivers. OMV never mounts it, so nothing
  writes to it in normal use.
- Each M.2 holds a normal one-disk OMV install. It has its own EFI partition (ESP) with GRUB, and `/boot` is on
  its own root. Kernel and GRUB updates write only to the M.2, in the standard Debian way.
- Gears no longer needs the Kingston USB sticks to boot. Stick A stays as the backup boot stick. It also holds
  both module images (QTS and rEFInd) and a menu script that writes either image back to the module.

## Why it works (tests on 2026-12-09 and 2026-12-10)

The TS-877 firmware (AMI Aptio, BIOS QZ14AR57, 2019) has **no SATA driver**. With all drivers connected, a UEFI
program sees only USB volumes. The fix is to bring the driver along:

| Test | Result |
|---|---|
| UEFI shell (Debian `efi-shell-x64`), started from GRUB | Blank screen. Not needed after the rEFInd test. |
| GRUB's own `ahci` module | Sees all 8 SATA disks, but takes many minutes (it probes every port). Boot failed. |
| rEFInd 0.14.2, its ext4 driver only | 13 volumes, all USB. Confirms: no SATA driver in the firmware. |
| rEFInd + EDK2 `AtaAtapiPassThruDxe` + `AtaBusDxe`, kernel started directly | Drivers load in under 1 s, all 19 volumes in about 1 s (including `omv-root`, `omv-standby`). OMV main booted. |
| Same, then a GRUB that boots from the M.2 (design B) | Works. The test GRUB searched all disks by UUID (about 35 s); the real setup doesn't search. |

- rEFInd: the Debian package `refind` 0.14.2, only unpacked (`apt-get download`) and never installed. Its
  postinst runs `refind-install`, which writes to the ESP and to NVRAM.
- The EDK2 drivers: built from Debian's `edk2` 2025.02 source package in a throwaway `debian:trixie` container
  (`MdeModulePkg/Bus/Ata/AtaAtapiPassThru` and `AtaBusDxe`, RELEASE, toolchain tag `GCC`). The script, the log
  and the sha256 sums are in `/root/dom-boot-test-2026-12-09/` on gears.
- Design A also works: rEFInd starts the kernel directly, with no GRUB and no ESP on the M.2. But the standby
  plugin is built around GRUB and an ESP, so design A would need days of plugin work. Design B needs no plugin
  change.

## How the boot works in the end

```
firmware #1 ─► boot module: rEFInd ─► loads AtaAtapiPassThruDxe, AtaBusDxe, ext4 driver
                                    ─► menu: main (ESP "OMV_EFI", default) │ standby (ESP "STANDBY_EFI")
                                    ─► GRUB on that M.2's ESP ─► kernel + initrd from that M.2's /boot
firmware #2 ─► stick A: the same rEFInd files (backup)
```

`refind.conf` (draft; the same file on stick A and on the module):

```
timeout 5
log_level 0
use_nvram true
textonly
scanfor internal                      # SATA only: USB sticks never get a menu entry
dont_scan_files \EFI\BOOT\BOOTX64.EFI # GRUB's removable copy (os-clone writes it too); one entry per disk
default_selection "OMV_EFI"           # ESP label of main
showtools reboot,shutdown,firmware
```

- **Labels.** The label of main's ESP is `OMV_EFI`. The reason: a later Rebuild (`os-clone --reverse`) always
  gives the new main's ESP the label `OMV_EFI`. os-clone sets the standby's labels, and you can't choose them:
  ESP `STANDBY_EFI`, root `omv-standby`, swap `standby-swap`. Nothing in `refind.conf` depends on the standby's
  labels.
- **Automatic fallback.** If main's M.2 is missing, its entry does not appear and the default does not match.
  rEFInd then starts the first entry it has. With `scanfor internal`, that entry is the standby. Step 4 tests
  this with main's M.2 removed.
- Check in step 1: the menu shows the FS label (`OMV_EFI`), not a GPT partition name. Also check that the M.2
  ESPs count as "internal" with the EDK2 drivers.

## Order of the steps

1 → 2 → 3 → 4 → 5 → 6. We re-make the standby and prove the fallback **before** we write the module:

- Until step 4, the old split standby (stick B + sdd, firmware entry `0003`) is still a fallback if step 1 goes
  wrong.
- We write the module only after we prove the whole chain from stick A, the fallback included.

Steps 1, 4 and 5 each need the owner's OK at the time of that step.

## Steps

### 0. Before

**Result of the first run (2026-12-10 19:26): stopped at the module check.** The module no longer matched the
2026-12-03 QTS image. A comparison found two changes, both in QTS's own partitions:

- 4 bytes in the ext2 superblock of partition 5 (QTS config): mount count 183 → 184, last write
  2026-12-07 14:31:38 (local time).
- 1 byte in partition 1: an ASCII `1` changed to `0` (file system block 3347).

gears' journal has no entries between 14:20 and a boot at 14:43 that day. Also, on 2026-12-07 the firmware had
put a legacy USB entry first in the boot order.

**Confirmed (2026-12-10, read-only checks, `scripts/migrate/step0-check-qts-boot.sh`): QTS booted once from the
module on 2026-12-07, at about 14:30.**

- The changed byte in partition 1 is in `/grub/grubenv`: `saved_entry` went from `1` to `0`. QTS's legacy GRUB
  toggles this value at each boot. Its `grub.cfg` alternates between "DOM kernel X86" and "DOM kernel X86
  backup". So QTS's GRUB ran.
- QTS mounted partition 5 (QTS config) one more time, and the last write was at 14:31:38. So the QTS kernel got
  as far as its config partition. The other QTS partitions did not change.
- We found no other writes by QTS. The data disks still have only their ZFS partitions (no `md` superblocks, no
  QTS partitions). `zpool status -x` is healthy, and `zpool history -il` shows imports by gears only. The M.2s
  and stick A have the expected partitions and mount counts.

**Second run, 2026-12-10 20:37–20:43: done.** The module image `qts-dom-2026-12-10.img` differs from the
original in exactly the 5 known bytes (1 in `grubenv`, 4 in partition 5's superblock). A second read gave the
same checksum. The run also made the OS image and the stick A ESP tar.

**Decision: accept the module as it is.** The changes are harmless, and step 5 overwrites the module anyway.
The second run of step 0 makes an image of the module as it is now (`qts-dom-2026-12-10.img`, the baseline for
step 5.1). Then it makes the OS image (b). The original 2026-12-03 image stays the restore copy.

**Lesson for other QNAP owners:** while legacy boot entries are on, any change to the USB sticks can make the
firmware fall back to the module's legacy entry. The firmware then starts QTS. Here QTS wrote nothing to the
other disks, but do not count on it. Switch legacy entries off as soon as Linux boots in UEFI mode.

- The standby copies stay **paused**. They paused after the accidental standby boot on 2026-12-10.
- Fresh OS image: run the openmediavault-backup job manually (`/` and `/boot`). Keep the stick A ESP tar.
- Make an image of the boot module as it is now (`qts-dom-2026-12-10.img`). Check that it differs from
  `qts-dom-2026-12-03.img` only in the known bytes.
- Dropped (owner, 2026-12-10): the copy of the QTS image on the SanDisk. Step 3 puts the USB copy of the QTS
  image onto stick A, before step 5 writes the module. Until then, the image is on gears and on a second machine.

### 1. Main M.2 to the one-disk layout (live, then one restart) — the owner's OK

The main M.2 (sdc, serial `<MAIN_M2_SERIAL>`) uses GPT: `sdc1` is swap (23.6 GB), `sdc2` is root. The ESP goes
where swap starts now. os-clone's layout check needs these:

- `/` (ext4) and `/boot/efi` (vfat) on the same disk.
- No separate `/boot` mount.
- `fstab` names them by `UUID=`, `PARTUUID=` or `LABEL=`.

The partition order does not matter.

1. Run `swapoff` and delete `sdc1`. Create `sdc1` = ESP 512 MiB (FAT32, label `OMV_EFI`) and `sdc3` = swap for
   the rest. The root partition `sdc2` does not move.
2. Copy `/boot` from stick A into the `/boot` directory on the root. Then change `fstab`: remove the `/boot`
   line, set `/boot/efi` = the new ESP **by UUID**, and set swap = the new UUID. Use the UUID for the ESP,
   because stick A's old ESP has the same label `OMV_EFI` until step 3.
3. Set `RESUME=` in `/etc/initramfs-tools/conf.d/resume` to the new swap UUID. Then run
   `update-initramfs -u -k all`. An out-of-date `RESUME` caused the 30-second boot delay on 2026-12-08.
4. Run `grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=debian --force-extra-removable
   --no-nvram`, then run `update-grub`. The debconf settings `update_nvram false` and
   `force_efi_extra_removable true` are already set.
5. Do a test boot through the SanDisk test stick, with the draft `refind.conf`. Check these points:
   - `/proc/cmdline` has no `/domtest`.
   - `/boot` is on `sdc2`.
   - rEFInd gets to the kernel in a few seconds.
   - The menu shows `OMV_EFI`.
   - `qnapd` is active.
   - The pools are healthy.

Way back: stick A still holds the old `/boot`, and its GRUB still points to the same root UUID. So firmware
entry `0005` still works until a kernel update. To undo the change fully, restore `fstab` and `resume` from the
copies in `/root/dom-boot-<date>/`.

**Result (2026-12-10, about 21:00–21:20): parts 1 to 4 done.** The first run stopped at `partx -a`. An earlier
`partx -d` had failed without a message, because udev was still busy with the old swap. So the kernel still had
the old partition 1. The new partition table was already on the disk. After a manual `partx -d`, a resume script
did the rest. The public script now lets udev settle, and it stops with a clear error at that point.

The state after the run:

- `sdc1`: ESP `OMV_EFI` (on `/boot/efi`).
- `sdc3`: swap (active).
- `/boot` on `sdc2`.
- `RESUME` = the new swap.
- GRUB on the ESP (`\EFI\debian\grubx64.efi` and `\EFI\BOOT\BOOTX64.EFI`).
- No NVRAM change, no os-prober entries.
- Stick A unchanged and not mounted.

Part 5 (test boot) was not done yet at that time.

**Test boot (part 5), 2026-12-10 21:39: passed, with one problem.** The path was: SanDisk → rEFInd (draft
config plus a log, a 10 s menu and the old standby hidden) → GRUB from `OMV_EFI` → kernel from `/boot` on the
root. `/proc/cmdline` had no `/domtest`, and `/boot` was on the root. The ESP and the swap were the new ones,
`qnapd` was active, and the pools were healthy. rEFInd needed 3 s for the drivers and the scan. The default
`OMV_EFI` matched the M.2's ESP, not stick A's ESP (a USB volume).

- **Problem: the EDK2 drivers print `ASSERT [AtaAtapiPassThruDxe] TimerLibNull.c(29)` many times**, before the
  menu and again while GRUB reads the kernel. The build used `MdeModulePkg.dsc`, which links the *null* timer
  library. Its `MicroSecondDelay()` does not wait, and it prints an ASSERT. So the driver's waits on the SATA
  controller last only as long as the screen output takes. The loader time was 49 s (stick A's GRUB: 6.5 s).
  It works here by luck. **Fix before step 3:** rebuild both drivers with a timer library that really waits
  (the firmware's `Stall()`) and without ASSERT output. Then test again from the SanDisk. Do not only turn off
  the ASSERT output: that is worse, because then the waits take no time at all.
- **Rebuilt 2026-12-10 21:50** (`scripts/build/edk2-build.sh` version 2 + `scripts/build/StallTimerLib/`): both
  drivers now link `StallTimerLib`, and `PcdDebugPropertyMask` = 0. In `StallTimerLib`, `MicroSecondDelay()` =
  the firmware's `Stall()`. This is the only timer call that the ATA drivers make, at 26 places. The build checks
  that the generated makefiles have no null TimerLib and no ASSERT strings. The new drivers are now on the
  SanDisk. The v1 drivers are in `\EFI\BOOT\drivers-v1\`.
- **Second test boot, 2026-12-10 22:00: passed.** Loader time 18 s (was 49 s). rEFInd needed 2 s for its
  drivers and the scan of 20 volumes. Then it waited for its 10 s menu to time out. Then GRUB waited for its own
  5 s timeout and loaded the kernel in about 1 s. Without the two menu waits, the SATA path takes about as long
  as a GRUB boot from USB. `qnapd` was active, and the pools were healthy.
- The menu also lists a direct-kernel entry from `omv-root` (from the ext4 driver), and the tools appear two
  times. In step 3, decide if the module needs the ext4 driver.

### 2. Turn off the standby's boot entry (standby plugin setting)

Do this right after step 1, before you remove any NVRAM entry.

1. In the standby plugin, go to **Settings › Advanced**.
2. Untick **"Add a boot entry for the standby"**.
3. Save and apply.

After this, copies and Rebuild make no `efibootmgr` calls. The Status page and the mails also stop checking the
boot order. No plugin change is needed.

### 3. Stick A becomes the backup rEFInd stick

> **Caution:** When you rewrite stick A, you lose step 1's way back. Start this step only after main has booted
> at least one time from its own ESP, with GRUB and the kernel from sdc (step 1.5).

Rewrite **stick A** (Kingston, serial `<STICK_A_SERIAL>`) with an MBR and two partitions:

- Partition 1: FAT32 512 MiB, type `ef`, label `REFIND_A`: rEFInd, the three drivers and `refind.conf`.
- Partition 2: exFAT, the rest of the stick, label `MODULE_IMG`. It holds the module images, each with its
  `.sha256`, plus the menu script `module-image.sh` and `README.txt` (both from `scripts/module-image/`). In this
  step it gets `qts-dom-2026-12-03.img`. Step 5 adds the rEFInd module image. The file system is exFAT, so a Mac
  or a Windows PC can also read it. Never put it in `fstab`. Mount it only to write or save an image.

Test the menu script here with `DRY_RUN=1` (show, check, and a write that stops before `dd`). Make stick A
firmware Boot Option #1 for now. Do not change stick B until step 4, because it still holds the current
standby's `/boot`. Keep firmware entry `0003` until step 4 is done. With `scanfor internal`, rEFInd does not
show the old standby, because its ESP is on stick B (a USB stick). So `0003` is the only way to boot it.

**Result (2026-12-10 22:30–22:40): done** (`scripts/migrate/step3-stick-a.sh`). First, stick A was saved (the
table + the first 2600 MiB, on gears). Then it was rewritten, with its old MBR signature kept.

- `REFIND_A`: rEFInd (the same binary as in Debian's package), icons, the two v2 drivers, the final
  `config/refind.conf`. All files were read back and compared.
- `MODULE_IMG`: the QTS image (checksum read back from the stick), `module-image.sh`, `README.txt`.
- The menu script passed its `DRY_RUN=1` test with the module set read-only. Show: "matches none", which is
  correct, because the module now differs from the 2026-12-03 image. Check: OK. Write: stopped at the dry run.
- New firmware entry "rEFInd stick A", first in BootOrder.
- **Test boot from stick A (22:43): passed**, by a normal restart (`BootCurrent` = the new entry). Loader time
  12 s: rEFInd's 5 s menu, GRUB's 5 s menu, about 2 s of work.

> **Warning: gap until step 4 (from the standby session).** From now on, the automatic fallback does not work.
> rEFInd on stick A scans only internal disks, and the old standby's ESP is on stick B (USB). If main's M.2
> failed, rEFInd would find nothing to start. It does not fall through to entry `0003`. A manual boot override
> to `0003` (stick B) still works. Keep `0003` and stick B until step 4 is done. Keep the time between steps 3
> and 4 short.

### 4. Standby M.2 in the same layout — the owner's OK (wipes sdd)

sdd (serial `<STANDBY_M2_SERIAL>`) now holds the split-layout standby (GPT: `omv-standby` root + `standby-swap`, no ESP).
For the one-disk layout, os-clone reports "holds something other than an earlier copy: wipe it first".

> **Caution:** Part 1 wipes sdd. Find the disk by its serial.

1. Wipe sdd. Find it by its serial. Run `wipefs` on its partitions and on the disk. This also removes the
   "standby started" mark.
2. The plugin keeps sdd's serial in Settings. The stick field does not apply in the one-disk layout. Its old
   value does no harm.
3. On the Status page, click **Resume**, then click **Clone now**. Clone now is the manual run that writes the
   new standby key (F3). Scheduled copies start only after this run. os-clone makes the standby GPT with
   ESP = 1, swap = 2, root = 3. Space needed: root's used bytes + main's swap size (about 23 GB) + 512 MiB.
4. Test: boot from stick A and pick the standby in the rEFInd menu. Check that `/proc/cmdline` has
   `os_clone=standby`. Then boot main again. After the test, do **Resume, then Clone now**. The test leaves the
   "started" mark, and copies pause by design.
5. Test the automatic fallback. Power off, then take main's M.2 out (or disconnect it). Power on with stick A.
   rEFInd must start the standby by itself. Power off, put the M.2 back, and boot main. Do **Resume, then Clone
   now** again.

**Result, parts 1–2 (2026-12-10 23:09–23:12, from the shell; the owner was away from the desk):** done
(`scripts/migrate/step4a-standby-wipe-and-copy.sh`). Shell equivalents of the plugin's buttons:

- Resume = `omv-standbysystemdisk resume`.
- Clone now = `omv-standbysystemdisk run clone`, run as a `systemd-run` unit so that an SSH drop does not stop
  it. Follow it with `journalctl -fu <unit>`.
- Check = `omv-standbysystemdisk run check`.

`sdd` was wiped, and the dry run was OK. The copy of 23.1 GiB took about 2 minutes (exit 0). `run check`: "The
standby looks startable". `sdd` now has ESP `STANDBY_EFI` (GRUB in `\EFI\debian\` and `\EFI\BOOT\`), swap
`standby-swap` and root `omv-standby`. Its GRUB passes `os_clone=standby` and its own root and resume UUIDs.
Plugin state: ok, layout single. Parts 3–4 (test boots) wait until someone can reach the console. If a standby
boot hangs with nobody at the box, gears stays down.

**Result, part 3 (2026-12-11 11:22–11:28): passed.** The owner picked the `STANDBY_EFI` entry in the rEFInd
menu, and GRUB started its normal entry. Results on the standby:

- `/` = `omv-standby` on the standby M.2 (found by serial).
- The cmdline had `os_clone=standby` and the standby's own root and resume UUIDs.
- `BOOT_IMAGE=/boot/vmlinuz` (the new GRUB on `STANDBY_EFI`).
- `booted-from-standby` true.
- `qnapd` active.

The watch timer (2 minutes after boot) wrote the "started" mark. Back on main (rEFInd default),
`omv-standbysystemdisk watch` paused the copies (reason "started"), as designed. Then came Resume and a copy from
the shell: exit 0, check "The standby looks startable". The owner asked to put off part 4 until later. On 2026-12-18 the owner cancelled part 4: to reach main's M.2,
too many other parts must come out first.

### 5. Write the boot module — the owner's explicit OK

> **Caution:** This step replaces QTS on the module. You can put QTS back at any time from
> `qts-dom-2026-12-03.img` (on gears in `/root/qts-dom-backup/`, on a second machine and on stick A's
> `MODULE_IMG`).

1. Make an image of the module as it is. Expected result: identical to `qts-dom-2026-12-10.img`, the image
   taken in step 0 after the accidental QTS boot. Use the menu script, choice 1.
2. Build the rEFInd module image as a file on gears, with the full size of the module. Start with a file of
   zeros. Then, through a loop device, add a new MBR and one FAT32 partition of 256 MiB, label `REFIND_DOM`,
   with the same files as stick A. Record its sha256 here. Copy it with its `.sha256` to stick A's `MODULE_IMG`
   partition.
3. Write the image to the module with the menu script (choice 2). The script reads it back and compares the
   checksum. The zeros overwrite all of QTS. This includes its legacy GRUB in the first sectors outside the
   partitions, so a legacy entry for the module cannot start an old boot loader. Any later change to the module
   shows as a different checksum (choice 1).
4. In the firmware, set Boot Option #1 = the module's UEFI entry and #2 = stick A. Disable all other entries.
   With the owner's OK, remove the old entries `OMV main` (0005), `OMV standby` (0003), the SanDisk entries
   (0008, 0009) and the legacy Kingston entries (`efibootmgr -B`). If the BIOS can turn off legacy (CSM) boot,
   turn it off.
5. Restart without the SanDisk. Check as in step 1.5. Then do a quick fallback check from the module: pick the
   standby in the menu one time, then boot main again. Then do Resume and Clone now.

**Result, parts 1–2 (2026-12-11 11:50–11:55, `scripts/migrate/step5a-build-module-image.sh`):** the module
(4,127,195,136 bytes) was read-only at block level for the whole run.

- 5.1: its sha256 equals the sha256 of `qts-dom-2026-12-10.img`, so nothing changed since step 0.
- 5.2: `refind-dom-2026-12-11.img`, the full size of the module. It has an MBR with one partition (start 2048,
  256 MiB, type ef), FAT32 `REFIND_DOM`, and the same 81 files as stick A's `REFIND_A`. sha256
  `c00dc4fb0dccc2895057f1692fbd4fe170136be68d49552b69a0c46a78572298`. The image and its `.sha256` were copied to
  stick A's `MODULE_IMG` and checked there (both images OK).

**Result, part 3 (2026-12-11 12:05–12:11, `scripts/migrate/step5b-write-module.sh`, the owner's explicit OK):**
the menu script ran as a systemd unit from stick A's `MODULE_IMG` (mounted read-only). It wrote
`refind-dom-2026-12-11.img` to the module and read it back: "OK: the module now holds refind-dom-2026-12-11.img".
The module now has one partition, FAT32 `REFIND_DOM`, 256 MiB. At that time, no firmware entry pointed to it.

**Result, part 4 (2026-12-11 12:26, `scripts/migrate/step5c-boot-entries.sh`, the owner's OK):** new entry
`rEFInd module` (Boot0004) first, `rEFInd stick A` (Boot0000) second. Deleted: `OMV main`, `OMV standby`, the
SanDisk's UEFI and legacy entries, and the two Kingston legacy entries. The standby plugin was checked first. Its
"boot entry" setting is off and applied (`NVRAM="no"` in `/etc/os-clone/os-clone.conf`), so the plugin does not
add `OMV standby` back. (The as-run script stopped after `efibootmgr -c`, because `diff` exits 1 under
`pipefail`. The rest was done manually at once. The public copy is fixed.) CSM was not changed yet.

**Result, part 5 (2026-12-11 12:34–12:40): passed.** The SanDisk was taken out (it was not mounted). Then gears
restarted from the shell, and nobody touched the menus. BootCurrent = the module's entry; `/` = main's root,
`/boot/efi` = `OMV_EFI`; `qnapd` active; no failed units; standby plugin state ok. Times: firmware 45.9 s, loader
12.3 s (rEFInd + 5 s menu + GRUB 5 s).

At this boot, the firmware added its own entries for the USB sticks that were present, after the two rEFInd
entries: a UEFI entry for stick B's ESP (old split-layout GRUB) and two Kingston legacy entries. These entries
come back at each boot while the sticks are in and CSM is on. Two actions remove them: wipe stick B (step 6) and
turn CSM off. Step 4.4 tests the standby boot from the module.

### 6. Clean up (done 2026-12-11, `scripts/migrate/step6-cleanup.sh`)

- Stick B: wipe it and keep it as a spare. (In step 8 it became the backup stick again. In step 10 it was
  removed from the NAS.)
- The SanDisk: wipe it (`DOMTEST` only; it holds no module image). It is no longer needed.
- On gears: delete `/domtest`. Remove `efi-shell-x64` (one apt run). Keep `/root/dom-boot-test-2026-12-09/`
  (drivers, scripts, logs) until the end state has run for a month.
- Update `docs/qnap-ts-877/current-boot-usb-stick.md` and the standby plugin's notes.

**Result:** stick B and the SanDisk were backed up and wiped, `/domtest` was deleted, and `efi-shell-x64` was
removed.

### 7. The generic Boot Bridge image (done 2026-12-11, evening) — the owner's explicit OK

Before each change, the standby session got a notice. Before each restart, openmediavault-qnap gave an OK.

1. **Stick A.** Back up `REFIND_A`. Replace its files with the files of `bootbridge.img` and gears' `local.conf`.
   Check each file against `IMAGE-INFO.txt`.
2. **Test boot from stick A** (BootNext to the stick A entry). Result: **passed.** The owner saw the new screen.
   rEFInd started OMV main by itself after 5 seconds (`default_selection`). Loader time 12.2 s.
3. **New module image**, the same method as step 5.1–5.2. Before the build, the module was identical to the step
   5 image. The new image holds the same 100 files as `REFIND_A`. It is also on `MODULE_IMG`.
4. **Write the module** with `module-image.sh`, as in step 5.3. The read-back check matched.
5. **New firmware boot entry.** The new image has a new MBR disk signature. The firmware entry of the module
   points to the disk signature, so the old entry no longer matched. A new entry for the module replaced it, first
   in BootOrder. Stick A stays second.
6. **Test boot from the module** (a normal restart). Result: **passed.** The firmware started the new module
   entry. rEFInd showed the new screen and started OMV main by itself. Loader time 12.1 s. `qnapd` was active,
   and the pools were healthy.

7. **Standby badge.** The standby plugin 8.0.2 was installed, and its copy put the standby badge on
   `STANDBY_EFI`.
8. **Diagnostic boot from stick A** with `log_level 1` in stick A's `local.conf` only. Result: **passed.** The
   standby showed the amber badge, and main the green badge. After the test, the setting was removed, and the
   files of stick A were checked again.
9. **The release file.** `bootbridge.img`, as it is (no `local.conf` settings), written with `dd` to the spare
   USB stick, started through the BIOS Boot Override menu. Result: **passed.** The menu showed each system one
   time: rEFInd hid the fallback copy `\EFI\BOOT\BOOTX64.EFI` by itself, because it is identical to
   `grubx64.efi`. rEFInd selected main, the system that started last, and main started.

![The Boot Bridge screen on gears after step 7](../assets/screenshots/refind-bootbridge-ts877.jpg)

**Times from the rEFInd log of the diagnostic boot:**

| From | To | Time |
|---|---|---|
| Start of rEFInd | Drivers loaded | Less than 1 s |
| Drivers loaded | 15 volumes found (both ESPs, both ext4 roots) | About 1 s |
| Volumes found | Menu on the screen, one `grubx64.efi` entry on each ESP | Less than 1 s |
| Menu | Start of GRUB (menu timeout) | 5 s |

rEFInd needs about 2 seconds before its menu shows. The other waits are the GRUB menu and the firmware. On
2026-12-11, the GRUB menu wait went from 5 to 3 seconds (`GRUB_TIMEOUT=3` in `/etc/default/grub`, then
`update-grub`). The standby copy takes the same setting. systemd-analyze gives 44 to 74 seconds for the firmware (49 seconds before Boot Bridge, in test 5). The
firmware takes longer after a USB change, because it adds new boot entries for the USB sticks. With CSM on, it
also adds legacy entries for each USB stick.

### 8. Back to two USB sticks (2026-12-12) — the owner's explicit OK

A start from power-off took 1 minute 42 seconds to the rEFInd screen when the firmware booted from the boot
module. Restarts and starts from a USB stick were about 60 seconds faster (test 7 of the
[test log](test-log-2026-12.md)). The owner chose: Boot Bridge only on USB sticks, and QTS back on the boot
module. Before each change, the standby session got a notice. Before each restart, openmediavault-qnap gave an
OK.

1. **Boot order:** stick A first, then the module entry (for the time of the change), then the EFI Shell.
   `efibootmgr` could not activate the EFI Shell entry ("Boot entry not found"). The owner activated it later in
   the BIOS.
2. **Stick B** becomes a copy of stick A. A new partition table with a **new random MBR disk ID**, `REFIND_B`
   (FAT32, 512 MiB) with the same files as `REFIND_A`, and `MODULE_IMG2` (exFAT) with the module images and the
   menu script. Each file was compared with stick A. A new firmware entry "rEFInd stick B", second in BootOrder.
   The disk ID must be different from stick A, because the firmware entry finds the stick by its disk ID.
3. **Test boot from stick B** (BootNext, restart). Result: **passed.** Firmware 53.8 s, OMV main, `qnapd`
   active. After the test, the firmware had changed the boot order by itself: it added a legacy entry for stick
   B, removed another legacy entry, and moved the EFI Shell to the end.
4. **QTS back on the boot module** with `module-image.sh` from stick A's `MODULE_IMG` (choice 2, the QTS image
   of 2026-12-03, `WRITE`). The write took 165 s. The read-back check matched. The firmware entry of rEFInd on
   the module was deleted.
5. **BIOS, Boot page** (the owner): Boot Option #1 stick A, #2 stick B, #3 the EFI Shell. The legacy entry of
   the module (`USB DISK MODULE PMAP`, which starts QTS) and the legacy entries of the sticks are disabled.
6. **Start from power-off.** Result: **passed, and fast** (the owner's stopwatch). gears started from stick A.
7. **rEFInd menu timeout** 3 seconds on both sticks (`timeout 3` in `local.conf`).
8. **Boot check:** `scripts/bootbridge-check/` installed on gears. 2 minutes after each start, it tells in the
   log and at login if gears did not start from stick A, if the sticks are no longer first in the boot order, or
   if the QTS entry is active. Email notifications of OMV are off on gears, so it sends no mail yet.

The boot now works like this:

```
firmware #1 ─► stick A: rEFInd ─► loads AtaAtapiPassThruDxe, AtaBusDxe
                                ─► menu: main (ESP "OMV_EFI", default) │ standby (ESP "STANDBY_EFI")
                                ─► GRUB on that M.2's ESP ─► kernel + initrd from that M.2's /boot
firmware #2 ─► stick B: the same files (backup)
firmware #3 ─► EFI Shell (stops here if both sticks fail; never QTS)
boot module: QTS, its legacy entry disabled
```

The standby plugin does not manage the sticks. It does not read or write firmware boot entries
(`NVRAM="no"`). Keep the sticks out of `/etc/fstab`, and do not put Boot Bridge files on `STANDBY_EFI`: each
copy replaces that ESP with the files of `OMV_EFI`.

### 9. Stick A on the boot module header (2026-12-17) — the owner's explicit OK

The boot module was removed, and stick A was connected to the boot module header `DOM1` with a cable (see
[the boot module header](boot-module-header.md)). The owner moved the wires of the cable to the other row first,
because it was wired for port 2. Before the start, the standby session got a notice. openmediavault-qnap gave an
OK.

1. **Start from power-off.** Result: **passed, and fast.** Firmware 42.2 s (with the boot module: about 110 s).
   gears started from stick A, OMV main, `qnapd` active (test 8 of the [test log](test-log-2026-12.md)).
2. **Boot order after the start:** stick A, stick B, the EFI Shell, then a new active legacy entry for the stick.
   The firmware removed the entries of the boot module by itself.

The boot now works like this:

```
firmware #1 ─► stick A on DOM1 (USB 2.0): rEFInd ─► the same as in step 8
firmware #2 ─► stick B in a rear port (backup)
firmware #3 ─► EFI Shell
boot module: removed, with QTS on it
```

### 10. Stick A as the only boot stick (2026-12-26) — the owner's request

The owner removed stick B for good, to use it for something else. An image of stick A replaces it as the
spare. No restart was needed. The standby session got a notice before the change.

1. Back up the boot entries and the `bootbridge-check` settings.
2. Clear `BOOTBRIDGE_BACKUP` in `/etc/default/bootbridge-check`.
3. Delete the boot entry of stick B (`efibootmgr -b <n> -B`).
4. Make an image of the start of stick A (the MBR and the ESP, 513 MiB). Make a second copy without partition 2
   in its partition table. This copy fits on any stick of 1 GB or more. It keeps stick A's disk ID, so the boot
   entry of stick A also starts a stick made from it. Both images are on the data pool.
5. Unplug stick B.
6. Run `bootbridge-check`. Result: **OK.** Boot order: stick A, the EFI Shell, then the legacy entries.

The boot now works like this:

```
firmware #1 ─► stick A on DOM1 (USB 2.0): rEFInd ─► the same as in step 8
firmware #2 ─► EFI Shell
spare:        an image of stick A, to write on a new stick if stick A fails
```

If stick A fails, write the image to a new stick, and put it on `DOM1`. Never connect a stick made from the
image while stick A is in the NAS: both have the same disk ID.

## Rules for later

- Never mount the boot module or the sticks in OMV, and keep them out of `fstab`.
- **To change Boot Bridge (since step 10):** change stick A, and boot from it. Then make a new image of stick A
  (as in step 10), so that the spare image stays the same as the stick.
- **After each USB change** (a stick or USB disk added, removed or written), check the boot order in the BIOS
  or with `bootbridge-check`. The firmware changes the order by itself after a USB change.
- To put rEFInd on the module again (as in steps 5 and 7), not needed since step 8:
  1. Change stick A's `REFIND_A` first, and boot from it.
  2. Build a new rEFInd module image.
  3. Put it on `MODULE_IMG`.
  4. Write it with the menu script.
  5. Record the new checksum.
  6. Check the firmware boot entry of the module. It points to the MBR disk signature of the module. To keep the
     entry valid, give the new image the disk signature of the old image (`label-id` in `sfdisk`). If the
     signature changes, make a new boot entry for the module, and put it first in BootOrder.
- The module holds QTS, and since step 9 it is out of the NAS. To start QTS, the NAS must not have data disks
  that you want to keep (QTS sees them as empty). Put the module back on `DOM1` instead of the cable. Then enable
  the legacy entry `USB DISK MODULE PMAP` in the BIOS, and put it first.
- To write a module image again: mount stick A's `MODULE_IMG` read-only, and run `bash module-image.sh`. Its
  `README.txt` tells you which BIOS entry to pick after that.
- After any test boot of the standby: Resume, then Clone now.
- To install another OS: start its installer in UEFI mode, and install onto an M.2. rEFInd finds any boot
  loader on an ESP. After the install, check that stick A is still Boot Option #1.
