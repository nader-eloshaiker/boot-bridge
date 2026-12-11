# Plan: boot OMV from the M.2 through the QNAP boot module (design B)

Status: **approved by the owner on 2026-12-10; step 0 done; steps 0–3 done; step 4 parts 1–3 done, part 4 (M.2 out) open; step 5 done (CSM still on); step 6 open** (see step 0). Steps 1 to 6 are not
done. How gears boots today: `docs/qnap-ts-877/current-boot-usb-stick.md`. Test details: `docs/qnap-ts-877/test-log-2026-12.md`.

## Goal

- The QNAP boot module (the "DOM") holds only a boot manager and three drivers. OMV never mounts it, so nothing
  writes to it in normal use.
- Each M.2 is a normal one-disk OMV install: its own EFI partition (ESP) with GRUB, and `/boot` on its own root.
  Kernel and GRUB updates write only to the M.2, the standard Debian way.
- The Kingston USB sticks are no longer needed to boot. Stick A stays as the backup boot stick, and it holds
  both module images (QTS and rEFInd) with a menu script that writes either one back to the module.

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

- rEFInd: Debian package `refind` 0.14.2, unpacked only (`apt-get download`), never installed, because its
  postinst runs `refind-install`, which writes to the ESP and to NVRAM.
- The EDK2 drivers: built from Debian's `edk2` 2025.02 source package in a throwaway `debian:trixie` container
  (`MdeModulePkg/Bus/Ata/AtaAtapiPassThru` and `AtaBusDxe`, RELEASE, toolchain tag `GCC`). Script, log and
  sha256 sums: `/root/dom-boot-test-2026-12-09/` on gears.
- Design A (rEFInd starts the kernel directly, no GRUB, no ESP on the M.2) also works, but the standby plugin is
  built around GRUB and an ESP, so it would need days of plugin work. Design B needs no plugin change.

## How the boot works in the end

```
firmware #1 ─► boot module: rEFInd ─► loads AtaAtapiPassThruDxe, AtaBusDxe, ext4 driver
                                    ─► menu: main (ESP "OMV_EFI", default) │ standby (ESP "STANDBY_EFI")
                                    ─► GRUB on that M.2's ESP ─► kernel + initrd from that M.2's /boot
firmware #2 ─► stick A: the same rEFInd files (backup)
```

`refind.conf` (draft, the same on stick A and the module):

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

- **Labels.** Main's ESP is `OMV_EFI`, because a later Rebuild (`os-clone --reverse`) always labels the new
  main's ESP `OMV_EFI`. The standby's labels are set by os-clone and can't be chosen: ESP `STANDBY_EFI`, root
  `omv-standby`, swap `standby-swap`. Nothing in `refind.conf` depends on the standby's labels.
- **Automatic fallback.** If main's M.2 is missing, its entry doesn't appear, the default doesn't match, and rEFInd
  starts the first entry it has. With `scanfor internal`, that's the standby. Step 4 tests it with main's M.2
  removed.
- Check during step 1: the menu shows the FS label (`OMV_EFI`), not a GPT partition name, and the M.2 ESPs count
  as "internal" with the EDK2 drivers.

## Order of the steps

1 → 2 → 3 → 4 → 5 → 6. The standby is re-made and the fallback proven **before** the module is written:

- Until step 4, the old split standby (stick B + sdd, firmware entry `0003`) is still a fallback if step 1 goes
  wrong.
- The module gets written only after the whole chain, the fallback included, is proven from stick A.

Steps 1, 4 and 5 need the owner's OK at that point.

## Steps

### 0. Before

**Result of the first run (2026-12-10 19:26): stopped at the module check.** The module no longer matches the
2026-12-03 QTS image. A compare found two changes, both in QTS's own partitions:

- 4 bytes in the ext2 superblock of partition 5 (QTS config): mount count 183 → 184, last write
  2026-12-07 14:31:38 (local time).
- 1 byte in partition 1: an ASCII `1` changed to `0` (file system block 3347).

gears' journal has no entries between 14:20 and a boot at 14:43 that day, and on 2026-12-07 the firmware had put
a legacy USB entry first in the boot order.

**Confirmed (2026-12-10, read-only checks, `scripts/migrate/step0-check-qts-boot.sh`): QTS booted once from the
module on 2026-12-07, at about 14:30.**

- The changed byte in partition 1 is in `/grub/grubenv`: `saved_entry` went from `1` to `0`. QTS's legacy GRUB
  flips this value on every start (its `grub.cfg` toggles between "DOM kernel X86" and "DOM kernel X86 backup").
  So QTS's GRUB ran.
- Partition 5 (QTS config) was mounted once more, last written 14:31:38. So the QTS kernel got as far as its
  config partition. The other QTS partitions did not change.
- QTS wrote nothing else that we can find: the data disks still have only their ZFS partitions (no `md`
  superblocks, no QTS partitions), `zpool status -x` is healthy, and `zpool history -il` shows imports by gears
  only. The M.2s and stick A have the expected partitions and mount counts.

**Second run, 2026-12-10 20:37–20:43: done.** The module image `qts-dom-2026-12-10.img` differs from the original
in exactly the 5 known bytes (1 in `grubenv`, 4 in partition 5's superblock), and a second read gave the same
checksum. The OS image and the stick A ESP tar are made.

**Decision: accept the module as it is.** The changes are harmless and step 5 overwrites the module anyway.
The second run of step 0 images the module as it is now (`qts-dom-2026-12-10.img`, the baseline for step 5.1),
then does the OS image (b). The original 2026-12-03 image stays the restore copy.

**Lesson for other QNAP owners:** while legacy boot entries are on, any change to the USB sticks can make the
firmware fall back to the module's legacy entry and start QTS. Here QTS wrote nothing to the other disks, but
don't count on it: switch legacy entries off once Linux boots in UEFI mode.

- The standby copies stay **paused** (they paused after the accidental standby boot on 2026-12-10).
- Fresh OS image: run the openmediavault-backup job by hand (`/` and `/boot`), and keep the stick A ESP tar.
- Image the boot module as it is now (`qts-dom-2026-12-10.img`), and check that it differs from
  `qts-dom-2026-12-03.img` only in the known bytes.
- Dropped (owner, 2026-12-10): the QTS image copy on the SanDisk. The USB copy of the QTS image goes onto stick A
  in step 3, before step 5 writes the module. Until then it is on gears and on a second machine.

### 1. Main M.2 to the one-disk layout (live, then one restart) — the owner's OK

The main M.2 (sdc, serial `<MAIN_M2_SERIAL>`) is GPT: `sdc1` swap 23.6 GB, `sdc2` root. The ESP goes where swap
starts. os-clone's layout check needs `/` (ext4) and `/boot/efi` (vfat) on the same disk, no separate `/boot`
mount, and `fstab` naming them by `UUID=`, `PARTUUID=` or `LABEL=`. The partition order doesn't matter.

1. `swapoff`, delete `sdc1`, create `sdc1` = ESP 512 MiB (FAT32, label `OMV_EFI`) and `sdc3` = swap for the rest.
   The root partition `sdc2` doesn't move.
2. Copy `/boot` from stick A into the `/boot` directory on the root, then switch `fstab`: `/boot` line removed,
   `/boot/efi` = the new ESP **by UUID** (stick A's old ESP has the same label `OMV_EFI` until step 3), swap =
   the new UUID.
3. `RESUME=` in `/etc/initramfs-tools/conf.d/resume` = the new swap UUID, then `update-initramfs -u -k all`.
   A stale `RESUME` caused the 30-second boot delay on 2026-12-08.
4. `grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=debian --force-extra-removable
   --no-nvram`, then `update-grub`. The debconf settings `update_nvram false` and
   `force_efi_extra_removable true` are already set.
5. Test boot through the SanDisk test stick, with the draft `refind.conf`. Check: `/proc/cmdline` has no
   `/domtest`, `/boot` is on `sdc2`, rEFInd to kernel in a few seconds, the menu shows `OMV_EFI`, `qnapd` is
   active and the pools are healthy.

Way back: stick A still holds the old `/boot`, and its GRUB still points at the same root UUID, so firmware entry
`0005` still works until a kernel update. To undo fully, restore `fstab` and `resume` from the copies in
`/root/dom-boot-<date>/`.

**Result (2026-12-10, about 21:00–21:20): parts 1 to 4 done.** The first run stopped at `partx -a`: an earlier
`partx -d` had failed without a message (udev was still busy with the old swap), so the kernel still had the old
partition 1. The disk's new table was already written; after a manual `partx -d`, a resume script did the rest.
The public script now settles udev and fails loudly there. Now: `sdc1` ESP `OMV_EFI` (on `/boot/efi`), `sdc3`
swap (active), `/boot` on `sdc2`, `RESUME` = the new swap, GRUB on the ESP (`\EFI\debian\grubx64.efi` and
`\EFI\BOOT\BOOTX64.EFI`), no NVRAM change, no os-prober entries. Stick A unchanged and not mounted. Part 5 (test
boot) not done yet.

**Test boot (part 5), 2026-12-10 21:39: passed, with one problem.** SanDisk → rEFInd (draft config plus a log, a
10 s menu and the old standby hidden) → GRUB from `OMV_EFI` → kernel from `/boot` on the root. `/proc/cmdline`
has no `/domtest`, `/boot` is on the root, the ESP and swap are the new ones, `qnapd` is active, pools healthy.
rEFInd needed 3 s for drivers and scan; the default `OMV_EFI` matched the M.2's ESP, not stick A's (a USB volume).

- **Problem: the EDK2 drivers print `ASSERT [AtaAtapiPassThruDxe] TimerLibNull.c(29)` many times**, before the
  menu and again while GRUB reads the kernel. The build used `MdeModulePkg.dsc`, which links the *null* timer
  library: its `MicroSecondDelay()` does not wait and prints an ASSERT. So the driver's waits on the SATA
  controller only last as long as the screen output takes. The loader time was 49 s (stick A's GRUB: 6.5 s).
  It works here by luck. **Fix before step 3:** rebuild both drivers with a timer library that really waits
  (the firmware's `Stall()`), and without ASSERT output; test again from the SanDisk. Turning off the ASSERT
  output alone would be worse: then the waits take no time at all.
- **Rebuilt 2026-12-10 21:50** (`scripts/build/edk2-build.sh` version 2 + `scripts/build/StallTimerLib/`): both
  drivers now link `StallTimerLib` (`MicroSecondDelay()` = the firmware's `Stall()`, the only timer call the ATA
  drivers make, at 26 places) and `PcdDebugPropertyMask` = 0. The build checks the generated makefiles: no null
  TimerLib, no ASSERT strings. On the SanDisk now; the v1 drivers are in `\EFI\BOOT\drivers-v1\`.
- **Second test boot, 2026-12-10 22:00: passed.** Loader time 18 s (was 49 s): rEFInd needs 2 s for its
  drivers and the scan of 20 volumes, then waits out its 10 s menu, then GRUB waits its own 5 s timeout and loads
  the kernel in about 1 s. Without the two menu waits the SATA path costs about as much as booting GRUB from USB.
  `qnapd` active, pools healthy.
- The menu also lists a direct-kernel entry from `omv-root` (from the ext4 driver), and the tools appear twice.
  Decide in step 3 whether the module needs the ext4 driver.

### 2. Turn off the standby's boot entry (standby plugin setting)

Right after step 1, before any NVRAM entry is removed: in the standby plugin, **Settings › Advanced**, untick
**"Add a boot entry for the standby"**, then save and apply. Copies and Rebuild then make no `efibootmgr` calls,
and the Status page and the mails stop checking the boot order. No plugin change is needed.

### 3. Stick A becomes the backup rEFInd stick

Start only after main has booted at least once from its own ESP, with GRUB and the kernel from sdc (step 1.5).
Rewriting stick A removes step 1's way back.

Rewrite **stick A** (Kingston, serial `<STICK_A_SERIAL>`), MBR, two partitions:

- Partition 1: FAT32 512 MiB, type `ef`, label `REFIND_A`: rEFInd, the three drivers and `refind.conf`.
- Partition 2: exFAT, the rest of the stick, label `MODULE_IMG`: the module images, each with its `.sha256`,
  the menu script `module-image.sh` and `README.txt` (both from `scripts/module-image/`). Now it gets
  `qts-dom-2026-12-03.img`; step 5 adds the rEFInd module image. exFAT, so a Mac or a Windows PC can read it too.
  It never goes into `fstab`; mount it only to write or save an image.

Test the menu script here with `DRY_RUN=1` (show, check, and a write that stops before `dd`). Make stick A
firmware Boot Option #1 for now. Stick B stays as it is until step 4, because it still holds
the current standby's `/boot`. Keep firmware entry `0003` until step 4 is done: with `scanfor internal`, rEFInd
doesn't show the old standby (its ESP is on stick B, a USB stick), so `0003` is its only way in.

**Result (2026-12-10 22:30–22:40): done** (`scripts/migrate/step3-stick-a.sh`). Stick A first saved (table +
the first 2600 MiB, on gears), then rewritten with its old MBR signature kept. `REFIND_A`: rEFInd (the same binary
as in Debian's package), icons, the two v2 drivers, the final `config/refind.conf`; all files read back and
compared. `MODULE_IMG`: the QTS image (checksum read back from the stick), `module-image.sh`, `README.txt`. The
menu script passed its `DRY_RUN=1` test with the module set read-only (show: "matches none", which is right, as
the module now differs from the 2026-12-03 image; check: OK; write: stopped at the dry run). New firmware entry
"rEFInd stick A", first in BootOrder. **Test boot from stick A (22:43): passed**, by a normal restart
(`BootCurrent` = the new entry). Loader time 12 s: rEFInd's 5 s menu, GRUB's 5 s menu, about 2 s of work.

**Gap until step 4 (from the standby session):** from now on the automatic fallback does not work. rEFInd on
stick A scans only internal disks, and the old standby's ESP is on stick B (USB). If main's M.2 failed, rEFInd
would find nothing to start; it does not fall through to entry `0003`. A manual boot override to `0003` (stick B)
still works. Keep `0003` and stick B until step 4 is done, and keep the time between steps 3 and 4 short.

### 4. Standby M.2 in the same layout — the owner's OK (wipes sdd)

sdd (serial `<STANDBY_M2_SERIAL>`) now holds the split-layout standby (GPT: `omv-standby` root + `standby-swap`, no ESP).
For the one-disk layout, os-clone reports "holds something other than an earlier copy: wipe it first".

1. Wipe sdd, found by serial: `wipefs` on its partitions and on the disk. This also removes the "standby started"
   mark.
2. The plugin keeps sdd's serial in Settings. The stick field no longer applies in the one-disk layout; its old
   value does no harm.
3. **Resume** on the Status page, then **Clone now**. Clone now is the manual run that writes the new standby key
   (F3); scheduled copies start only after it. os-clone makes the standby GPT as ESP = 1, swap = 2, root = 3.
   Space needed: root's used bytes + main's swap size (about 23 GB) + 512 MiB.
4. Test: boot from stick A, pick the standby in the rEFInd menu, check `os_clone=standby` in `/proc/cmdline`,
   then boot main again. **Resume, then Clone now** (the test leaves the "started" mark, and copies pause by
   design).
5. Test the automatic fallback: power off, take main's M.2 out (or disconnect it), power on with stick A. rEFInd
   must start the standby by itself. Power off, put the M.2 back, boot main. **Resume, then Clone now** again.

**Result, parts 1–2 (2026-12-10 23:09–23:12, from the shell; the owner was away from the desk):** done
(`scripts/migrate/step4a-standby-wipe-and-copy.sh`). Shell equivalents of the plugin's buttons: Resume =
`omv-standbysystemdisk resume`; Clone now = `omv-standbysystemdisk run clone` (run as a `systemd-run` unit, so an
SSH drop doesn't stop it; follow it with `journalctl -fu <unit>`); check = `omv-standbysystemdisk run check`.
`sdd` wiped, dry run OK, copy of 23.1 GiB in about 2 minutes (exit 0). `run check`: "The standby looks startable".
`sdd` is now ESP `STANDBY_EFI` (GRUB in `\EFI\debian\` and `\EFI\BOOT\`), swap `standby-swap`, root
`omv-standby`; its GRUB passes `os_clone=standby` and its own root and resume UUIDs. Plugin state: ok, layout
single. Parts 3–4 (test boots) wait until someone can reach the console: a standby boot that hangs with nobody at
the box leaves gears down.

**Result, part 3 (2026-12-11 11:22–11:28): passed.** The owner picked the `STANDBY_EFI` entry in the rEFInd menu;
GRUB started its normal entry. On the standby: `/` = `omv-standby` on the standby M.2 (found by serial),
`os_clone=standby` and the standby's own root and resume UUIDs in the cmdline, `BOOT_IMAGE=/boot/vmlinuz` (the
new GRUB on `STANDBY_EFI`), `booted-from-standby` true, `qnapd` active. The watch timer (2 minutes after boot)
wrote the "started" mark. Back on main (rEFInd default): `omv-standbysystemdisk watch` paused the copies (reason
"started"), as designed; Resume, then a copy from the shell: exit 0, check "The standby looks startable". Part 4
is put off until later, at the owner's request.

### 5. Write the boot module — the owner's explicit OK

This replaces QTS on the module. QTS can be put back at any time from `qts-dom-2026-12-03.img` (on gears in
`/root/qts-dom-backup/`, on a second machine and on stick A's `MODULE_IMG`).

1. Image the module as it is (expected: identical to `qts-dom-2026-12-10.img`, the image taken in step 0 after
   the accidental QTS start). Menu script, choice 1.
2. Build the rEFInd module image as a file on gears, the full size of the module: a file of zeros, then (through a
   loop device) a new MBR, one FAT32 partition of 256 MiB, label `REFIND_DOM`, with the same files as stick A.
   Record its sha256 here, and copy it with its `.sha256` to stick A's `MODULE_IMG` partition.
3. Write it to the module with the menu script (choice 2), which reads it back and compares the checksum. The
   zeros overwrite all of QTS, also its legacy GRUB in the first sectors outside the partitions, so a legacy
   entry for the module can't start an old boot loader. Any later change to the module shows up as a different
   checksum (choice 1).
4. Firmware: Boot Option #1 = the module's UEFI entry, #2 = stick A, everything else disabled. Remove the old
   entries `OMV main` (0005), `OMV standby` (0003), the SanDisk entries (0008, 0009) and the legacy Kingston
   entries (`efibootmgr -B`), with the owner's OK. If the BIOS can turn off legacy (CSM) boot, turn it off.
5. Restart without the SanDisk, and check as in step 1.5. Quick fallback check from the module: pick the standby
   in the menu once, then main again, then Resume and Clone now.

**Result, parts 1–2 (2026-12-11 11:50–11:55, `scripts/migrate/step5a-build-module-image.sh`):** the module
(4,127,195,136 bytes) was set read-only at block level for the whole run. 5.1: its sha256 equals
`qts-dom-2026-12-10.img`, so nothing changed since step 0. 5.2: `refind-dom-2026-12-11.img`, the full size of
the module; MBR with one partition (start 2048, 256 MiB, type ef), FAT32 `REFIND_DOM`, the same 81 files as
stick A's `REFIND_A`. sha256 `c00dc4fb0dccc2895057f1692fbd4fe170136be68d49552b69a0c46a78572298`. Copied with its
`.sha256` to stick A's `MODULE_IMG` and checked there (both images OK).

**Result, part 3 (2026-12-11 12:05–12:11, `scripts/migrate/step5b-write-module.sh`, the owner's explicit OK):**
the menu script, run from stick A's `MODULE_IMG` (mounted read-only) as a systemd unit, wrote
`refind-dom-2026-12-11.img` to the module and read it back: "OK: the module now holds refind-dom-2026-12-11.img".
The module now has one partition, FAT32 `REFIND_DOM`, 256 MiB. No firmware entry points at it yet.

**Result, part 4 (2026-12-11 12:26, `scripts/migrate/step5c-boot-entries.sh`, the owner's OK):** new entry
`rEFInd module` (Boot0004) first, `rEFInd stick A` (Boot0000) second; deleted `OMV main`, `OMV standby`, the
SanDisk's UEFI and legacy entries and the two Kingston legacy entries. The standby plugin was checked first: its
"boot entry" setting is off and applied (`NVRAM="no"` in `/etc/os-clone/os-clone.conf`), so it does not add
`OMV standby` back. (The as-run script stopped after `efibootmgr -c`, because `diff` exits 1 under `pipefail`;
the rest was done by hand at once. The public copy is fixed.) CSM not changed yet.

**Result, part 5 (2026-12-11 12:34–12:40): passed.** The SanDisk was taken out (it was not mounted), then a
restart from the shell, with nobody touching the menus. BootCurrent = the module's entry; `/` = main's root,
`/boot/efi` = `OMV_EFI`; `qnapd` active; no failed units; standby plugin state ok. Times: firmware 45.9 s, loader
12.3 s (rEFInd + 5 s menu + GRUB 5 s). At this boot the firmware added its own entries for the USB sticks
present, after the two rEFInd entries: a UEFI entry for stick B's ESP (old split-layout GRUB) and two Kingston
legacy entries. They come back at each boot while the sticks are in and CSM is on: wiping stick B (step 6) and
turning CSM off remove them. The standby boot from the module is tested in step 4.4.

### 6. Clean up

- Stick B: wipe, keep as a spare.
- The SanDisk: wipe it (`DOMTEST` only; it holds no module image). It is no longer needed.
- On gears: delete `/domtest`; remove `efi-shell-x64` (one apt run); keep `/root/dom-boot-test-2026-12-09/`
  (drivers, scripts, logs) until the end state has run for a month.
- Update `docs/qnap-ts-877/current-boot-usb-stick.md` and the standby plugin's notes.

## Rules for later

- Never mount the boot module in OMV, and keep it out of `fstab`.
- To change the module (new rEFInd, new drivers): change stick A's `REFIND_A` first and boot from it. Then build
  a new rEFInd module image, put it on `MODULE_IMG`, write it with the menu script, and record the new checksum.
- To go back to QTS (or to rEFInd): mount stick A's `MODULE_IMG` and run `bash module-image.sh`. See its
  `README.txt` for the BIOS entry to pick afterwards.
- After any test boot of the standby: Resume, then Clone now.
- To install another OS: start its installer in UEFI mode and install onto an M.2. rEFInd finds any boot loader
  on an ESP. Afterwards, check that the module is still Boot Option #1.
