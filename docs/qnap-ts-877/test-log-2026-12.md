# Test log: booting from SATA on a QNAP TS-877 (December 2026)

> **Warning:** This document describes one machine with one disk layout. The serial numbers, UUIDs and addresses
> are placeholders (for example `<ROOT_UUID>`). Do not copy the commands as they are. There is no warranty. For
> your own NAS, use the [install guide](../install.md).

The firmware of the TS-877 boots only from USB. The tests had two questions. Can the TS-877 boot an OS from its
internal SATA M.2 slots? And can the QNAP boot module (the internal "USB DISK MODULE", 3.8 GB) hold a small boot
stage that is never written to?

All tests ran from a spare USB stick (SanDisk Ultra Fit, 29 GB, FAT32 partition labelled `DOMTEST`). The stick was
selected once through **Save & Exit → Boot Override** in the BIOS. Nothing on the normal boot path changed during
the tests. The scripts are in `scripts/tests/`. Each script finds the stick by its serial number and checks its
label before it writes to it.

## The machine

- QNAP TS-877, AMD Ryzen, AMI Aptio firmware (BIOS `QZ14AR57`, 2019-09-12, UEFI 2.70, "American Megatrends
  5.13"). Secure Boot is off. The BIOS has no CSM, no storage option ROM and no SATA boot setting.
- SATA controllers (all AHCI, PCI class 0106): AMD 300 Series chipset `1022:43b7` (the two M.2 slots), AMD FCH
  `1022:7901`, and three ASMedia 106x `1b21:0625` (the disk bays).
- Disks at the time of the tests: 2 × M.2 SATA (OMV main and its standby copy), 2 × 2.5" SSD, 4 × 3.5" HDD (ZFS).
- OMV boots through GRUB on a USB stick, with `/` on the M.2. See `docs/qnap-ts-877/current-boot-usb-stick.md`.

## Test 1: UEFI shell (2026-12-09)

The test used Debian's `efi-shell-x64` (EDK2 shell 2025.02, which has the `connect`, `map` and `drivers`
commands). A GRUB menu on the stick started it with `chainloader`. QNAP's built-in shell has no `connect` command.

Result: **blank screen**. There was no prompt and no reaction to keys. We did not continue this test, because
test 3 answered the same question.

## Test 2: GRUB's own AHCI driver (2026-12-09)

The test used a standalone GRUB (`grub-mkstandalone`, Proxmox's GRUB 2.12) with a built-in config and
`insmod ahci`. With this module, GRUB talks to the SATA controllers itself, without the firmware.

- `ls` listed `(ahci0) (ahci1) (ahci12) … (ahci15) (ahci24) (ahci25)`: all 8 SATA disks.
- This took **many minutes**, one port at a time. The probable cause is a timeout on each unused port. The
  ASMedia controllers seem to be the slow ones.
- The kernel boot from the M.2 with this method **failed** inside GRUB, after more than 30 minutes. We did not
  record the error message.
- After `insmod ahci`, even a chainload of another boot loader was slow. The cause: each `search` went through
  the slow driver.

This method is not usable for daily boots.

## Test 3: rEFInd, firmware drivers only (2026-12-10)

The test used rEFInd 0.14.2 from Debian's `refind` package. We unpacked the package with `apt-get download` +
`dpkg-deb -x`.

Do not install the package. Its postinst runs `refind-install`, which writes to the ESP and to the NVRAM boot
entries.

rEFInd loaded its own `ext4_x64.efi`. This makes rEFInd connect all drivers to all controllers (the same as
`connect -r`).

The log (`log_level 1`, UTF-16) was written next to rEFInd on the stick. It showed:

- 13 volumes: the QNAP boot module's partitions, the test stick and the two Kingston boot sticks.
  **No SATA volume.**

Result: **the firmware has no SATA driver at all**. The problem is not a driver that the firmware does not
connect.

Trap: in rEFInd, `timeout -1` means "start the default entry at once". rEFInd started the first boot loader that
it found. This was the GRUB of the standby system, so the machine booted the standby system by accident. To
prevent this:

- Use `timeout 0` (wait for a key).
- Restrict what rEFInd scans.
- Set `default_selection`.

## Test 4: rEFInd + EDK2 AHCI drivers, kernel started directly (2026-12-10)

The test used two drivers from EDK2's `MdeModulePkg`. We built them from Debian's `edk2` 2025.02 source in a
temporary `debian:trixie` container (`scripts/build/edk2-build.sh`, about 75 s):

| Driver | What it does | Size |
|---|---|---|
| `AtaAtapiPassThruDxe.efi` | Talks to AHCI controllers (`EFI_ATA_PASS_THRU`) | 43 KB |
| `AtaBusDxe.efi` | Makes a `BlockIo` device for each disk | 25 KB |

Both drivers go into rEFInd's `drivers_x64/` folder, next to `ext4_x64.efi`. The firmware already has the
partition and FAT drivers.

Lines from the rEFInd log:

```
07:37:46 - Starting ext4_x64.efi / AtaAtapiPassThruDxe.efi / AtaBusDxe.efi   (all return 0)
07:37:47 - Identified volume … (USB volumes)
07:37:48 - Identified volume 'omv-root', of type ext4
07:37:48 - Identified volume 'omv-standby', of type ext4
07:37:48 - Identified 19 volumes
```

Result: **the drivers load in less than 1 s, and the M.2s appear in about 1 s.** rEFInd started the kernel of OMV
main directly from the M.2 (EFI stub, options from `refind_linux.conf` next to the kernel). The kernel command
line showed the test marker. `/` was on the M.2, and all services started.

## Test 5: rEFInd + EDK2 drivers, then GRUB (design B, 2026-12-10)

rEFInd started a standalone GRUB on the stick. This GRUB used **no `insmod ahci`**. GRUB reads the disks through
UEFI `BlockIo`, which the EDK2 drivers now supply.

Result: **works.** OMV main booted with the test marker. `systemd-analyze` showed: firmware 49 s, loader 88 s (a
40 s wait in the rEFInd menu, then GRUB). The GRUB part took about 46 s. About 35 s of this was the
`search --fs-uuid` of the test config over each disk, including the large HDDs. A GRUB installed on the M.2's own
ESP reads its config from its own disk. It should not need that search. Step 1 of the plan will measure this.

## Summary

| Route | Result |
|---|---|
| Firmware's own SATA driver | None |
| UEFI shell (`connect -r`) | Didn't start (blank screen) |
| GRUB's own `ahci` module | Sees all disks, but takes minutes; boot failed |
| rEFInd + EDK2 drivers, kernel directly (design A) | Works, fast |
| rEFInd + EDK2 drivers, then GRUB (design B) | Works; the slow part was the test config's search |

We chose design B, because the standby-copy plugin (openmediavault-standbysystemdisk) expects a normal one-disk
layout with an ESP and GRUB. The plan is in `docs/qnap-ts-877/boot-module-plan.md`.

## Side finding: the QNAP boot module was written to (2026-12-10)

Step 0 of the plan compares the module with its 2026-12-03 image. The module was different in two places, both
inside QTS's own partitions (step 0 of the plan has the details). The probable cause: on 2026-12-07, the firmware
started QTS from the module on its own. Before this, a USB change made the firmware put a legacy entry first.
**Keep the legacy `USB DISK MODULE` entry disabled. Check the boot order after each USB change.**

## Test 6: design B from the real layout, and the TimerLib problem (2026-12-10)

Step 1 of the plan gave the main M.2 its own ESP and put `/boot` on the root. After this step, gears booted in this
sequence: SanDisk → rEFInd → GRUB on the M.2's ESP → kernel from the M.2. The boot worked, but the screen filled
with `ASSERT [AtaAtapiPassThruDxe] TimerLibNull.c(29): ((BOOLEAN)(0==1))`. This occurred before the rEFInd menu,
and again when GRUB read the kernel. The loader time (systemd-analyze) was 49 s, against 6.5 s for GRUB from a USB
stick.

Cause: `MdeModulePkg.dsc` is for compile tests. It links two libraries:

- `BaseTimerLibNullTemplate`. Its `MicroSecondDelay()` does not wait and ASSERTs.
- `UefiDebugLibConOut`. It prints the ASSERT on the screen.

Thus each wait of the AHCI driver lasted only as long as one line of screen output. The earlier tests (4 and 5)
used the same drivers. This was part of the cause of their slow loader times (55 s and 88 s).

Fix: build version 2 (`scripts/build/edk2-build.sh` with `scripts/build/StallTimerLib/`). It has two per-driver
overrides in the DSC:

- A small TimerLib that calls the firmware's `Stall()`.
- `PcdDebugPropertyMask` = 0.

`Stall()` needs no platform timer (ACPI PM timer, APIC or TSC frequency), so it suits any x86 QNAP.

Do not only turn off the ASSERT output. If you do only that, the waits take no time at all.

Result with version 2 (2026-12-10 22:00): no ASSERT output, and a loader time of 18 s instead of 49 s. Of the
18 s:

- rEFInd took 2 s (drivers + scan of 20 volumes).
- The rEFInd menu took 10 s (test setting).
- The GRUB menu took 5 s (`GRUB_TIMEOUT=5`).

## Test 7: a slow start from power-off with the boot module (2026-12-12)

After step 7 of the plan, the owner saw a slow start. From power-off, the BIOS start-up screen (the screen where
ESC or Delete opens the BIOS setup) came after about 30 seconds. The rEFInd screen came after 1 minute 42 seconds.
Before the boot module held rEFInd, the NAS started from a USB stick, and the start was fast.

**What the firmware time of Linux includes.** On the TS-877, `/sys/firmware/acpi/fpdt/boot/firmware_start_ns`
is `0`. Thus the firmware time of `systemd-analyze` starts at power-on, and it includes the full start of the
firmware. On 2026-12-12, the 108.9 s firmware time of one start agreed with the owner's stopwatch.

**What is not the cause:**

- **A slow read of the boot module.** In the BIOS setup, "Boot Override" to the rEFInd entry of the boot module
  started rEFInd at once. The firmware performance table (FPDT) shows 16 ms to load rEFInd from the boot module.
- **A BIOS setting.** All pages of the BIOS setup were checked. Memory test at start (MBIST) is disabled. The
  BIOS has no Fast Boot, CSM, network stack or USB timeout setting.

**The firmware times (systemd-analyze, from the journal):**

| Start | Boot device | Firmware time |
|---|---|---|
| Restart | Boot module | 44.3 s |
| From power-off | Boot module | 112.8 s |
| From power-off | Boot module | 108.9 s (stopwatch: 1 min 42 s to the rEFInd screen) |
| From power-off | USB stick A (one-time boot) | 51.5 s |
| Restart (`systemctl reboot`) | Boot module | 46.3 s |
| Restart | USB stick B (one-time boot) | 53.8 s |
| From power-off, after the change to USB sticks | USB stick A | Fast (stopwatch). The 78 s of Linux include time in the BIOS setup. |
| From power-off, after the change to USB sticks (no BIOS setup) | USB stick A | 52.7 s |

**Result:** only a start **from power-off** that **boots from the boot module** is slow, by about 60 seconds.
Restarts are normal, and starts from a USB stick are normal, also from power-off.

The tests cannot tell the cause. One of these is possible:

- The QNAP firmware waits or does more checks when it boots from the boot module after power-on.
- This boot module (from about 2017) needs a long time after power-on before it answers.

A test with a modern USB device on the boot module header can tell the two apart (see
[the boot module header](boot-module-header.md)). Test 8 did this: the old boot module was the cause.

**Decision:** gears starts from two USB sticks, and the boot module holds QTS again (step 8 of the plan).

## Test 8: a USB stick on the boot module header (2026-12-17)

The boot module was removed. USB stick A (Boot Bridge, the same stick as in test 7) was connected to the boot
module header `DOM1` with a "USB 2.0 header to USB-A" cable. The cable was wired for port 2, and its wires had to
move to the other row first (see [the boot module header](boot-module-header.md)). Stick B stayed in a rear port.

**Result:** gears started from stick A (`BootCurrent` = stick A, OMV main, `qnapd` active, `bootbridge-check`
OK).

| Start | Boot device | USB speed | Firmware time |
|---|---|---|---|
| From power-off | Stick A on `DOM1` | 480 Mb/s | **42.2 s** |

The full start took 1 minute 25 seconds: firmware 42.2 s, loader 8.6 s, kernel 14.4 s, user space 19.8 s. The
owner's stopwatch: about 5 seconds from the BIOS start-up screen to the rEFInd screen. With the boot module, this
took about 72 seconds.

**Conclusion:** the old boot module caused the slow start from power-off, not the QNAP firmware. The firmware
does not wait longer for a device on `DOM1`. USB 2.0 is not the cause either: on `DOM1` the stick runs at USB 2.0
speed, and it starts faster than in a USB 3.0 port at the rear.

After the start, the firmware had removed the entries of the boot module from the boot order, and had added an
active legacy entry for the stick after the EFI Shell.
