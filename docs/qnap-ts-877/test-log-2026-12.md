# Test log: booting from SATA on a QNAP TS-877 (December 2026)

The question: can the TS-877 boot an OS from its internal SATA M.2 slots, given that its firmware only boots
from USB? And can the QNAP boot module (the internal "USB DISK MODULE", 3.8 GB) hold a small boot stage that is
never written to?

All tests ran from a spare USB stick (SanDisk Ultra Fit, 29 GB, FAT32 partition labelled `DOMTEST`), picked once
through **Save & Exit → Boot Override** in the BIOS. Nothing on the normal boot path changed during the tests.
Scripts: `scripts/tests/`. Every script finds the stick by its serial number and checks its label before it
writes.

## The machine

- QNAP TS-877, AMD Ryzen, AMI Aptio firmware (BIOS `QZ14AR57`, 2019-09-12, UEFI 2.70, "American Megatrends
  5.13"). Secure Boot is off. The BIOS has no CSM, storage option ROM or SATA boot setting.
- SATA controllers (all AHCI, PCI class 0106): AMD 300 Series chipset `1022:43b7` (the two M.2 slots), AMD FCH
  `1022:7901`, and three ASMedia 106x `1b21:0625` (the drive bays).
- At the time: 2 × M.2 SATA (OMV main and its standby copy), 2 × 2.5" SSD, 4 × 3.5" HDD (ZFS).
- OMV boots through GRUB on a USB stick, with `/` on the M.2. See `docs/qnap-ts-877/current-boot-usb-stick.md`.

## Test 1: UEFI shell (2026-12-09)

Debian's `efi-shell-x64` (EDK2 shell 2025.02, which has `connect`, `map` and `drivers`), started from a GRUB
menu on the stick with `chainloader`. QNAP's built-in shell has no `connect` command.

Result: **blank screen**, no prompt, no reaction to keys. Not followed up, because test 3 answered the same
question.

## Test 2: GRUB's own AHCI driver (2026-12-09)

A standalone GRUB (`grub-mkstandalone`, Proxmox's GRUB 2.12) with the config built in, and `insmod ahci`.
GRUB then talks to the SATA controllers itself, without the firmware.

- `ls` listed `(ahci0) (ahci1) (ahci12) … (ahci15) (ahci24) (ahci25)`: all 8 SATA disks.
- It took **many minutes**, one port at a time, probably because of a timeout on each unused port. The ASMedia
  controllers seem to be the slow ones.
- Booting the kernel from the M.2 this way **failed** inside GRUB, after more than 30 minutes. The error message
  wasn't captured.
- After `insmod ahci`, even a chainload of another boot loader became slow, because every `search` went through
  the slow driver.

Not usable for daily boots.

## Test 3: rEFInd, firmware drivers only (2026-12-10)

rEFInd 0.14.2 from Debian's `refind` package, unpacked with `apt-get download` + `dpkg-deb -x`. Don't install
the package: its postinst runs `refind-install`, which writes to the ESP and to the NVRAM boot entries. rEFInd
loaded its own `ext4_x64.efi`, which makes it connect all drivers to all controllers (the same as `connect -r`).

Log (`log_level 1`, written next to rEFInd on the stick, UTF-16):

- 13 volumes: the QNAP boot module's partitions, the test stick and the two Kingston boot sticks.
  **No SATA volume.**

Result: **the firmware has no SATA driver at all**, not just one it doesn't connect.

Trap: in rEFInd, `timeout -1` means "start the default entry at once". It started the first boot loader it found,
which was the standby system's GRUB, so the machine booted the standby system by accident. Use `timeout 0` (wait
for a key), restrict what rEFInd scans, and set `default_selection`.

## Test 4: rEFInd + EDK2 AHCI drivers, kernel started directly (2026-12-10)

Two drivers from EDK2's `MdeModulePkg`, built from Debian's `edk2` 2025.02 source in a throwaway
`debian:trixie` container (`scripts/build/edk2-build.sh`, about 75 s):

| Driver | What it does | Size |
|---|---|---|
| `AtaAtapiPassThruDxe.efi` | Talks to AHCI controllers (`EFI_ATA_PASS_THRU`) | 43 KB |
| `AtaBusDxe.efi` | Makes a `BlockIo` device for each disk | 25 KB |

Both go into rEFInd's `drivers_x64/` folder, next to `ext4_x64.efi`. The firmware already has the partition and
FAT drivers.

From the rEFInd log:

```
07:37:46 - Starting ext4_x64.efi / AtaAtapiPassThruDxe.efi / AtaBusDxe.efi   (all return 0)
07:37:47 - Identified volume … (USB volumes)
07:37:48 - Identified volume 'omv-root', of type ext4
07:37:48 - Identified volume 'omv-standby', of type ext4
07:37:48 - Identified 19 volumes
```

Result: **drivers load in under 1 s, the M.2s appear in about 1 s.** rEFInd booted OMV main's kernel straight
from the M.2 (EFI stub, options from `refind_linux.conf` next to the kernel). The kernel command line showed the
test marker, `/` was the M.2, and all services came up.

## Test 5: rEFInd + EDK2 drivers, then GRUB (design B, 2026-12-10)

A standalone GRUB on the stick, started by rEFInd. **No `insmod ahci`**: GRUB reads the disks through UEFI
`BlockIo`, which the EDK2 drivers now provide.

Result: **works.** OMV main booted with the test marker. `systemd-analyze`: firmware 49 s, loader 88 s (40 s of
it waiting in the rEFInd menu, then GRUB). The GRUB part took about 46 s, of which about 35 s was the test
config's `search --fs-uuid` over every disk, including the large HDDs. A GRUB installed on the M.2's own ESP reads
its config from its own disk and shouldn't need that search. To be measured in the plan's step 1.

## Summary

| Route | Result |
|---|---|
| Firmware's own SATA driver | None |
| UEFI shell (`connect -r`) | Didn't start (blank screen) |
| GRUB's own `ahci` module | Sees all disks, but takes minutes; boot failed |
| rEFInd + EDK2 drivers, kernel directly (design A) | Works, fast |
| rEFInd + EDK2 drivers, then GRUB (design B) | Works; the slow part was the test config's search |

Design B was chosen because the standby-copy plugin (openmediavault-standbysystemdisk) expects a normal one-disk
layout with an ESP and GRUB. Plan: `docs/qnap-ts-877/boot-module-plan.md`.

## Side finding: the QNAP boot module was written to (2026-12-10)

The plan's step 0 compares the module with its 2026-12-03 image. It differed in two places, both inside QTS's own
partitions (details in the plan, step 0). The likely cause: the firmware once started QTS from the module by
itself on 2026-12-07, after a USB change made it put a legacy entry first. **Keep the legacy `USB DISK MODULE`
entry disabled, and check the boot order after any USB change.**

## Test 6: design B from the real layout, and the TimerLib problem (2026-12-10)

After step 1 of the plan (main M.2 with its own ESP and `/boot` on the root), gears booted SanDisk → rEFInd →
GRUB on the M.2's ESP → kernel from the M.2. It worked, but the screen filled with
`ASSERT [AtaAtapiPassThruDxe] TimerLibNull.c(29): ((BOOLEAN)(0==1))`, before the rEFInd menu and again while GRUB
read the kernel. Loader time (systemd-analyze): 49 s, against 6.5 s for GRUB from a USB stick.

Cause: `MdeModulePkg.dsc` is meant for compile tests. It links `BaseTimerLibNullTemplate`, whose
`MicroSecondDelay()` does not wait and ASSERTs, and `UefiDebugLibConOut`, which prints the ASSERT on the screen.
So every wait of the AHCI driver lasted only as long as one line of screen output. The earlier tests (4 and 5)
had the same drivers; their slow loader times (55 s and 88 s) were partly this.

Fix: build version 2 (`scripts/build/edk2-build.sh` with `scripts/build/StallTimerLib/`): a small TimerLib that
calls the firmware's `Stall()`, and `PcdDebugPropertyMask` = 0, both as per-driver overrides in the DSC. Using
`Stall()` needs no platform timer (ACPI PM timer, APIC or TSC frequency), so it suits any x86 QNAP. Don't only turn
off the ASSERT output: then the waits take no time at all.

Result with version 2 (2026-12-10 22:00): no ASSERT output, loader time 18 s instead of 49 s. Of the 18 s, rEFInd
took 2 s (drivers + scan of 20 volumes), its menu 10 s (test setting) and GRUB's menu 5 s (`GRUB_TIMEOUT=5`).
