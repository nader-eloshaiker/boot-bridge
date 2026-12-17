# Install guide

Boot Bridge lets an x86 QNAP NAS start an operating system from its internal SATA disks or SATA M.2 SSDs. The
QNAP firmware cannot read these disks, because it has no SATA driver. Boot Bridge adds that driver.

Boot Bridge is a small boot image. It holds rEFInd (a boot menu), two SATA drivers, a theme and a configuration.
You write the image to a USB stick. At each start, rEFInd loads the drivers, finds the systems on your disks, and
starts the system that you select.

> **Warning:** Boot Bridge is tested on a TS-877 only. Other models will probably work the same way, but nobody
> has tested them. There is no warranty. A mistake can make your NAS unable to start, and you can lose data.
> Read each step before you do it. See [Tested models](models.md).

## Choose your path

**Most people need only the [quick install](#quick-install).** It uses the ready-made image and a USB stick. You
do not build anything, and nothing on the NAS changes except the BIOS boot order.

| Path | Who it is for | What changes on the NAS |
|---|---|---|
| **[Quick install](#quick-install)** (recommended) | Everyone. Start here. | Only the BIOS boot order. Remove the USB stick, and the NAS starts as before. |
| [Keep the NAS starting](#keep-the-nas-starting-optional) (recommended after the quick install) | Everyone whose NAS must start without help: a second USB stick, a safe boot order and a warning after a wrong start. | The BIOS boot order. On Linux, an optional small service. |
| [Put a USB stick on the boot module header](#put-a-usb-stick-on-the-boot-module-header) | Optional. Only after the quick install works, if you want the stick inside the NAS and QTS out of the way. On the TS-877, this was the fastest start from power-off. | The boot module comes out, and keeps QTS. A cable goes on its header. |
| [Put Boot Bridge on the boot module](#put-boot-bridge-on-the-boot-module) | Optional. Only after the quick install works, if you want no USB stick in the NAS. On the TS-877, a start from power-off was slower from the old boot module. | The boot module. This replaces QTS. |
| [Put QTS back on the boot module](#put-qts-back-on-the-boot-module) | Only if you wrote Boot Bridge to the boot module and want QTS again. | The boot module gets its saved QTS image again. |
| [Build the image yourself](#build-the-image-yourself) | Only to add a driver (for example NVMe), change the theme, or compare a release with the source. | Nothing. You get your own copy of the image, and then do the quick install with it. |

---

## Quick install

### What you need

Your operating system must have:

- A UEFI installation on a SATA disk or a SATA M.2 SSD.
- Its own EFI system partition (ESP), with GRUB or another UEFI boot loader in it.

`/boot` can be on the root file system. GRUB reads it without help from Boot Bridge.

You also need a USB stick. The size is not important.

### Steps

1. Download `bootbridge.img` and `bootbridge.img.sha256` from the [Releases](https://github.com/nader-eloshaiker/boot-bridge/releases) page.
2. Check the download:
   - On Linux, run `sha256sum -c bootbridge.img.sha256`.
   - On macOS, run `shasum -a 256 -c bootbridge.img.sha256`.

> **Caution:** The next step erases all data on the USB stick.

3. Write `bootbridge.img` to the USB stick. Use [balenaEtcher](https://etcher.balena.io/), Raspberry Pi Imager,
   or `dd if=bootbridge.img of=<STICK> bs=4M conv=fsync`.
4. Put the USB stick into a USB port of the NAS.
5. Start the NAS.
6. Select the USB stick in the BIOS boot menu. To start from the stick each time, make it the first entry in the
   BIOS boot order.

The Boot Bridge screen shows the systems on your disks. After 5 seconds, rEFInd starts the system that you
started last.

Keep the USB stick in the NAS. It is now the boot device. **The quick install is complete.**

### If no system shows

1. Put the USB stick into a computer.
2. Open the file `EFI/BOOT/local.conf` in a text editor.
3. Add the line `log_level 1` at the end, and save the file.
4. Start the NAS from the USB stick.
5. In the Boot Bridge menu, select the shut-down icon.
6. Put the USB stick into a computer, and open `EFI/BOOT/refind.log`.
7. Find the list of volumes in the log.

Use the list to find the cause:

| The log shows | Cause and action |
|---|---|
| Only USB volumes | The drivers do not work with your SATA controller. Report your NAS model with the "Model report" issue form. |
| Your SATA disks, but no system | The system has no UEFI boot loader in its ESP. Install one. |
| Nothing from an NVMe M.2 SSD | Release 0.1.0 has no NVMe driver. An image that you build from the current source has one. See [Build the image yourself](#build-the-image-yourself). |

When you are done, remove the `log_level 1` line. Without it, rEFInd never writes to the USB stick.

---

## Adjust the menu (optional)

The quick install works without these changes. Use this part only to change how the menu works or looks.

### Settings

The image has one configuration file for all NAS models, `EFI/BOOT/refind.conf`. Do not change it. Put your own
settings in `EFI/BOOT/local.conf`. rEFInd reads `local.conf` last, so its settings replace the same settings in
`refind.conf`.

The USB stick has a FAT file system. You can edit `local.conf` on Linux, macOS or Windows.

| Setting | What it does | Without the setting |
|---|---|---|
| `default_selection "OS_EFI"` | Starts this system when nobody selects one. Use the label of its ESP, or a word from its menu text. | rEFInd starts the system that you started last. |
| `dont_scan_files + OS_EFI:\EFI\BOOT\BOOTX64.EFI` | Removes the second copy of GRUB on that ESP from the menu. See [One system shows two times](#one-system-shows-two-times). | Some systems show two times. |
| `timeout 10` | Shows the menu for 10 seconds. With `0`, the menu waits until you select a system. | 5 seconds. |

Rules for `local.conf`:

- Put each comment on its own line. rEFInd does not accept a comment after a value.
- A line that starts with `#` is a comment. Remove the `#` to use a setting from the template.

### Find the label of an ESP

The menu text under the icons shows the label. For example, `Boot EFI\debian\grubx64.efi from OS_EFI` shows the
label `OS_EFI`.

If the menu text shows a size (for example `from 512 MiB FAT volume`), the ESP has no label. Give it a label:

1. Start the system.
2. Find the ESP with `findmnt -no SOURCE /boot/efi`.
3. Look at `/etc/fstab`. If it finds the ESP by its label, change the label there too.
4. Set the label with `fatlabel <ESP> OS_EFI`. Use 11 characters or fewer: capital letters, digits and `_`.

### A standby system

> **Caution:** Set `default_selection` if you have a standby copy of your system. Without it, rEFInd starts the
> system that you started last. After you start the standby one time, rEFInd continues to start the standby.

Set `default_selection` to the label of the main system's ESP. If the main disk is not there, its menu entry is
not there either. rEFInd then starts the first entry in the menu, which is the standby.

### One system shows two times

Many Linux systems have two copies of GRUB in their ESP:

| Path in the ESP | Purpose |
|---|---|
| `EFI\debian\grubx64.efi` | The usual copy. The folder name changes with the system, for example `EFI\ubuntu`. |
| `EFI\BOOT\BOOTX64.EFI` | The fallback copy. The firmware starts it when it has no boot entry for the disk, for example after you move the disk to a different computer. |

rEFInd shows each boot loader that it finds. Thus the menu shows two icons for one system. The menu text of the
second icon is `Boot Fallback boot loader from <LABEL>`. Both icons start the same GRUB and the same system, so
the second icon causes no problem. It only makes the menu longer.

On a NAS whose firmware has its own SATA driver, each SATA disk can show two times: one time from the firmware
driver and one time from Boot Bridge. Such a NAS does not need Boot Bridge. See [Tested models](models.md).

rEFInd removes the fallback copy from the menu by itself if the two files are identical. On the TS-877 with
OpenMediaVault 8 (Debian 13), they are identical, and each system shows one time. The copies are different, for
example, when the fallback copy is from an older installation, or when the system uses shim for Secure Boot.
Do the steps below only if a system shows two times.

#### Remove the second icon

1. Find the label of the ESP (see [Find the label of an ESP](#find-the-label-of-an-esp)).
2. Open `EFI/BOOT/local.conf` on the USB stick.
3. Add this line, with your label in place of `OS_EFI`:

   ```
   dont_scan_files + OS_EFI:\EFI\BOOT\BOOTX64.EFI
   ```

4. For more than one ESP, put all of them on the same line, with commas between them:

   ```
   dont_scan_files + OMV_EFI:\EFI\BOOT\BOOTX64.EFI,STANDBY_EFI:\EFI\BOOT\BOOTX64.EFI
   ```

5. Start the NAS from the USB stick, and make sure that each system shows one time.

> **Caution:** Always put the label before the path. Without a label, rEFInd removes `\EFI\BOOT\BOOTX64.EFI` on
> all disks. Some systems (for example TrueNAS CORE and other FreeBSD systems) have only that copy. These systems
> then do not show in the menu.

> **Caution:** Keep the `+` after `dont_scan_files`. Without it, the line replaces rEFInd's own list of files
> that it does not show (shim, MokManager, memory tests and shells). These files then show as menu entries.

### Mark each system with a badge

The Boot Bridge screen shows a small badge on each system icon. The legend under the logo tells what each badge
means:

| Badge | Meaning |
|---|---|
| Green play symbol | Normal system. This is the default. |
| Amber pause symbol | Standby copy of a different system. |
| Blue clock arrow | Backup or older copy. |

rEFInd reads the badge from the file `/.VolumeBadge.png` in the ESP of each system. A system without this file
gets the green badge. You do not have to do anything for a normal system.

The OpenMediaVault standby plugin (os-clone, release 8.0.2 and later) sets the standby badge after each copy.
When the standby becomes the new main system, the plugin removes the badge.

On a different Linux system, set the badge with `scripts/bootbridge-tag`:

1. Copy the script and the badges to the system:

   ```sh
   install -m 755 scripts/bootbridge-tag /usr/local/sbin/
   install -d /usr/share/bootbridge/badges
   install -m 644 config/theme/bootbridge/badges/*.png /usr/share/bootbridge/badges/
   ```

2. Set the badge. Use `standby`, `backup` or `normal`:

   ```sh
   bootbridge-tag backup
   ```

3. Make sure that the badge is correct: run `bootbridge-tag show`.

A tool that copies a full ESP also copies its badge file. After such a copy, set the badge on the copy again.

### More options

- **Your own icon for a system.** Put a PNG image of 128 × 128 pixels next to the boot loader of the system. Give
  it the name of the boot loader, for example `EFI/debian/grubx64.png` next to `grubx64.efi`. The image replaces
  the rEFInd icon for that menu entry only. Without it, rEFInd selects the icon from the folder name of the boot
  loader. Thus OpenMediaVault shows the Debian icon.
- **A standby system disk.** A second SATA disk can hold a copy of the system, with its own ESP. rEFInd shows
  both systems. If the main disk is not there, rEFInd starts the first remaining entry. The TS-877 case study
  uses an OpenMediaVault plugin that copies the system disk.
- **QNAP hardware on OpenMediaVault.** Boot Bridge only starts the system. For the fans, LEDs, buttons and
  front LCD of the NAS under OpenMediaVault, use the [openmediavault-qnap](https://nader-eloshaiker.github.io/openmediavault-qnap/) plugin.
- **Your own menu entry.** A `menuentry` in `local.conf` shows only if `scanfor` includes `manual`, for example
  `scanfor manual,internal`. Without `manual`, rEFInd ignores the entry.
- **Text mode.** For a text menu, remove the theme's `include` line from `refind.conf`, and add `textonly`.

---

## Keep the NAS starting (optional)

The quick install works with one USB stick. Use this part if the NAS must start without your help, for example
after a power failure.

### A second USB stick

A USB stick can fail. A second stick with the same files starts the NAS when the first one does not.

1. Write `bootbridge.img` to the second stick, the same way as to the first stick.
2. Copy `EFI/BOOT/local.conf` from the first stick to the second stick.
3. Give the second stick a new disk ID. Do this on Linux, with the stick in the computer and not mounted:

   ```sh
   sfdisk --disk-id <STICK2> 0x$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')
   ```

4. Put both sticks into USB ports of the NAS.
5. In the BIOS, make the first stick Boot Option #1 and the second stick Boot Option #2.

Two sticks that you write from the same image have the same disk ID. The firmware boot entries and
`bootbridge-check` find a stick by its disk ID, so they cannot tell the two sticks apart. Step 3 prevents this.

When you change a setting, change both sticks. Start one time from each stick to make sure that both work.

### The firmware changes the boot order

The firmware of the TS-877 (AMI Aptio) changes its boot entries by itself when it sees a different set of USB
devices at the start:

- When a stick is not there, the firmware changes its entry to a placeholder. The entry does not start the stick
  again when it comes back. Make the entry again.
- For each USB disk that it sees, the firmware adds a legacy entry (for example `KingstonDataTraveler 3.0PMAP`).
- It can move entries to a different place in the boot order.

This occurs after you add, remove or write a USB stick or a USB disk before the start, and after a reset of the
BIOS settings (for example, a CMOS battery that is empty). Normal restarts with the same USB devices do not
change the order. Moving a stick to a different USB port does not change it either.

> **Caution:** After each USB change, check the boot order in the BIOS. A USB disk with a backup that is
> connected during the start can get an entry before your sticks.

Set the boot order like this:

| Boot option | Entry |
|---|---|
| #1 | The first Boot Bridge stick |
| #2 | The second Boot Bridge stick |
| #3 | `UEFI: Built-in EFI Shell` |
| All others | Disabled |

If both sticks fail, the NAS stops at the EFI Shell. Thus it does not start a different system by accident.

> **Warning:** Keep the legacy entry of the boot module (on the TS-877, `USB DISK MODULE PMAP`) disabled while
> the boot module holds QTS. QTS sees disks with other file systems (for example ZFS or ext4 from Linux) as empty
> disks, and can offer to initialize them.

### Get a warning after a wrong start

`scripts/bootbridge-check/` holds a small check for Linux systems. Two minutes after each start, it reads the
firmware boot entries and tells you if:

- The NAS started from the second stick, so the first stick possibly failed.
- The sticks are no longer first in the boot order, or the firmware removed the entry of a stick.
- An entry that must stay disabled (for example the QTS entry of the boot module) is active.

The check only reads the boot entries. It never changes them. It writes its result to the system log, shows
warnings at login, and sends a mail if mail works on the system. On OpenMediaVault, turn on the email
notifications (System > Notification) for the mail.

1. Copy the files to the system:

   ```sh
   cd scripts/bootbridge-check
   install -m 755 bootbridge-check /usr/local/sbin/
   install -m 644 bootbridge-check.default /etc/default/bootbridge-check
   install -m 644 bootbridge-check.service bootbridge-check.timer /etc/systemd/system/
   install -m 755 90-bootbridge-check /etc/update-motd.d/
   ```

2. Show the boot entries with their disk IDs:

   ```sh
   bootbridge-check ids
   ```

3. In `/etc/default/bootbridge-check`, set `BOOTBRIDGE_PRIMARY` to the disk ID of the first stick, and
   `BOOTBRIDGE_BACKUP` to the disk ID of the second stick.
4. Start the check:

   ```sh
   systemctl daemon-reload
   systemctl enable --now bootbridge-check.timer
   systemctl start bootbridge-check.service
   bootbridge-check status
   ```

The status shows `OK` lines when all is correct, and `WARNING` lines when not.

A system that copies itself to a standby disk also copies the check. On the standby, the check reports that the
standby started, which is also useful.

---

## Advanced (optional)

> **Note:** Most people do not need this part. The quick install is a complete installation.

### Put a USB stick on the boot module header

The boot module is a small USB disk on a 9-pin USB 2.0 header on the motherboard. You can remove it, and connect
a Boot Bridge USB stick to the same header with a cable. Then:

- The stick is inside the NAS.
- QTS cannot start by accident, because the boot module with QTS is not in the NAS. You do not write to the boot
  module, and you can put it back at any time.
- On the TS-877, the start from power-off was the fastest of all: 42 seconds of firmware time, against about 52
  seconds from a rear USB port and about 110 seconds from the old boot module. See test 8 of
  [the TS-877 test log](qnap-ts-877/test-log-2026-12.md).

You need a "USB 2.0 9-pin header to USB-A female" cable with one USB-A socket, and space for the stick inside the
NAS. On the TS-877, fans are above the boot module, so check the space first.

> **Warning:** The header on the TS-877 has no key, and it has only one USB port (pins 1, 3, 5, 7). A plug in the
> wrong direction can connect +5 V to ground. Many single-socket cables are wired for the other port (pins 2, 4,
> 6, 8). Such a cable does not fit in any direction. Do these steps with the NAS off and unplugged. See
> [the boot module header](qnap-ts-877/boot-module-header.md) for the pins, the check of the cable and how to
> move its wires.

1. Make sure that the quick install works, and that the stick has its own firmware entry (see
   [A second USB stick](#a-second-usb-stick)).
2. Shut down the NAS, and disconnect the power cable.
3. Remove the boot module. Find its pin 1: it is in the row of the blocked hole, at the other end.

   ![The socket of the TS-877 boot module, from the hole side: the blocked hole (pin 9) at the right end of the top row, and pin 1 at the left end, next to "CN1"](assets/dom1/boot-module-socket.jpg)

4. Compare the cable plug with the boot module. The red wire must be at the same place as pin 1 of the module. If
   it is not, move the wires to the other row of the plug, or use a different cable.
5. Measure from the red wire to the black wire with a meter. It must be open.
6. Put the plug on the header in the same direction as the boot module, with red on pin 1.
7. Put the Boot Bridge stick into the cable's USB-A socket.
8. Connect the power cable, and start the NAS.
9. Make sure that the NAS started from the stick (`efibootmgr | head -1`, or `bootbridge-check`).
10. Check the boot order. The firmware removes the entries of the boot module and can add new entries for the
    stick.

Put the boot module in an anti-static bag, with a note that it holds QTS. To return to QTS, put it back on the
header.

### Put Boot Bridge on the boot module

The NAS has a small internal USB disk, the boot module. It holds the boot files of QTS. You can write the Boot
Bridge image to the boot module. Then no USB stick is necessary. Do this only after the quick install works.

> **Caution:** This procedure replaces QTS on the boot module. Save the boot module first. The saved image is
> the only way back to QTS (see [Put QTS back on the boot module](#put-qts-back-on-the-boot-module)).

> **Note:** On the TS-877, a full-size image was written to the boot module. Nobody has written the 128 MiB image
> directly to a boot module yet.

> **Note:** On the TS-877, a start from power-off took about 60 seconds longer when the firmware started from the
> old boot module than from a USB stick. Restarts were not slower. The old module caused it: a USB stick on the
> same header started fast. See tests 7 and 8 of [the TS-877 test log](qnap-ts-877/test-log-2026-12.md). A stick
> on the header (see [Put a USB stick on the boot module header](#put-a-usb-stick-on-the-boot-module-header)) is
> possibly the better choice on your model too.

Do these steps as root on the NAS, in the system that the USB stick starts. Device names change at each start, so
find them each time:

```sh
lsblk -o NAME,SIZE,TRAN,MODEL,SERIAL,LABEL     # on most models, the boot module is "USB DISK MODULE", 4-8 GB
```

> **Caution:** Do not mount the boot module while you work on it. Do not put it in `/etc/fstab`.

1. Put `scripts/module-image/module-image.sh`, `bootbridge.img` and `bootbridge.img.sha256` in one folder on a
   data disk, for example `/root/bootbridge`.
2. Run `bash module-image.sh`, and select choice 3 to save the boot module. The script reads the boot module two
   times and compares the checksums.
3. Copy the saved image and its `.sha256` file to a different computer.

> **Caution:** The next step writes to the boot module.

4. Run `bash module-image.sh` again. Select choice 2, select `bootbridge.img`, and type `WRITE`. The script
   writes the image, reads the boot module again, and compares it with the image.
5. Add a firmware boot entry for the boot module:

   ```sh
   efibootmgr -c -d <MODULE> -p 1 -L "Boot Bridge" -l '\EFI\BOOT\BOOTX64.EFI'
   efibootmgr        # the new entry is first; write down its number
   ```

6. Put the new entry first and the USB stick second, with `efibootmgr -o`.
7. Delete old entries for disks that the firmware cannot read, with `efibootmgr -B -b <number>`.
8. In the BIOS, disable the legacy (non-UEFI) entry of the boot module.
9. Remove the USB stick, and restart the NAS.
10. Make sure that `efibootmgr | head -1` shows the Boot Bridge entry as `BootCurrent`.

Keep the USB stick as a spare, second in the boot order. If the boot module fails, the firmware starts the USB
stick.

The firmware can add entries again for USB sticks that are in the NAS. These entries cause no problem when they
come after the Boot Bridge entry.

To make a change later, change the USB stick first, and start from it. Then write the new image to the boot
module with `module-image.sh`.

### Put QTS back on the boot module

Use this procedure to make the NAS a QTS NAS again. It writes the saved QTS image back to the boot module. You
need the image that you saved in step 2 of [Put Boot Bridge on the boot module](#put-boot-bridge-on-the-boot-module).
If you used only the quick install, you do not need this procedure: remove the USB stick, and QTS starts.

> **Warning:** QTS sees disks with other file systems (for example ZFS or ext4 from Linux) as empty disks. It can
> offer to initialize them. Before QTS starts, remove the disks with data that you want to keep.

Do these steps as root on the NAS, in the system that Boot Bridge starts:

1. Put `module-image.sh`, the saved QTS image and its `.sha256` file in one folder on a data disk. Use the same
   folder as before, for example `/root/bootbridge`.
2. Run `bash module-image.sh`, and select choice 4. Make sure that the QTS image shows `OK`.

> **Caution:** The next step writes to the boot module and replaces Boot Bridge.

3. Select choice 2, select the QTS image, and type `WRITE`. The script writes the image, reads the boot module
   again, and compares it with the image.
4. Delete the firmware entry of Boot Bridge on the boot module, with `efibootmgr -B -b <number>`. It points to
   the Boot Bridge image, which is no longer there.
5. Shut down the NAS.
6. Remove the Boot Bridge USB stick, and the data disks that you want to keep.
7. Start the NAS, and open the BIOS.
8. Enable the legacy (non-UEFI) entry of the boot module, and make it the first entry in the boot order. QTS
   starts only from this entry.
9. Save the settings, and restart. QTS starts.

If you have no saved image of your boot module, use QNAP's "NAS Recovery Guide for x86-based NAS". It writes a
new QTS image to the boot module.

#### Example: the TS-877

On the TS-877, the parts of this procedure look like this:

| Item | On the TS-877 |
|---|---|
| Boot module in `lsblk` | Model `USB DISK MODULE`, 3.8 GB. |
| Saved QTS image | `qts-dom-2026-12-03.img`, 3.8 GB, the full boot module, saved before any change. |
| Boot Bridge on the boot module | Written with `module-image.sh`, choice 2. The read-back check was OK. |
| Firmware entry of Boot Bridge | A UEFI entry for the boot module, first in the boot order. Delete it in step 4. |
| BIOS (AMI Aptio) | **Boot** page, **Boot Option #1**. QTS starts from the legacy entry `USB DISK MODULE PMAP`, the entry without `UEFI:` in its name. |

> **Note:** On 2026-12-12, steps 1 to 4 were done on the TS-877. The QTS image went back to the boot module, and
> the read-back check was OK. Steps 5 to 9 were not done, because the TS-877 continues to use OpenMediaVault. It
> starts from two Boot Bridge USB sticks, and the legacy entry of the boot module stays disabled. QTS started from
> this legacy entry before the first change to the boot module.

### Build the image yourself

Build the image yourself only if you want to:

- Add a driver (for example for NVMe).
- Change the theme or the settings.
- Compare a release with the source.

You need Docker on Linux or macOS. On a Mac with Apple silicon, Docker runs the x86-64 build in emulation.

1. Get the source:

   ```sh
   git clone https://github.com/nader-eloshaiker/boot-bridge.git
   cd boot-bridge
   ```

2. To put your own settings into the image, edit `config/local.conf`.
3. Build the image:

   ```sh
   scripts/build/make-image.sh
   ```

4. Do the [quick install](#quick-install) with your image, from step 3.

The script does these steps:

1. It builds the two SATA drivers (`AtaAtapiPassThruDxe.efi` and `AtaBusDxe.efi`) from the `edk2` source of
   Debian, in a `debian:trixie` container. This takes 1 to 40 minutes. The drivers stay in
   `scripts/build/out/`, and the next build uses them again. To build them again, delete them.
2. It gets rEFInd from the `refind` package of Debian. It unpacks the package, but does not install it.
3. It makes `scripts/build/out/bootbridge.img` (128 MiB). It also writes `bootbridge.img.sha256`, and
   `IMAGE-INFO.txt` with the versions and a checksum for each file. Use these checksums to compare your build
   with a release, file by file.

To see the boot menu before you write the image to a USB stick, run `scripts/build/test-image-qemu.sh`. See
[Test the image in a virtual machine](vm-test.md).

The build uses `StallTimerLib` in place of the empty timer library of EDK2. Without it, the drivers show ASSERT
messages and the start is slow. See [the TS-877 test log](qnap-ts-877/test-log-2026-12.md), test 6.

The build also makes the `NvmExpressDxe` driver of EDK2 for NVMe M.2 SSDs, and puts it in `drivers_x64`, with
the same `StallTimerLib`. Release 0.1.0 does not have this driver. A test on a TS-x53D with a QM2 card showed that the driver finds
the NVMe SSDs ([the TS-x53D NVMe test](ts-x53d-nvme-test.md)). Nobody has started a system from an NVMe SSD
with it yet. The virtual
machine test with `NVME=1` shows only that the image works with an NVMe disk, because the virtual firmware has
its own NVMe driver.

---

## Trademarks

QNAP, QTS and TS-877 are trademarks of QNAP Systems, Inc. Boot Bridge is not related to QNAP, and QNAP does not
support it.
