# Booting OpenMediaVault on a QNAP TS-877

> **Warning:** This document describes one machine with one disk layout. The serial numbers, UUIDs and addresses
> are placeholders (for example `<ROOT_UUID>`). Do not copy the commands as they are. There is no warranty. For
> your own NAS, use the [install guide](../install.md).

> **Note:** This document tells how gears booted before 2026-12-11. Since 2026-12-11, gears boots from rEFInd on
> its boot module. See [the plan](boot-module-plan.md).

This document tells how gears (QNAP TS-877) was set up to boot OpenMediaVault 8 after QTS. The work was done on
2026-12-03. The BIOS of the TS-877 cannot boot from a SATA disk. Thus the OMV boot files went onto the internal USB
boot module of QNAP (the "DOM"), next to QTS. OMV itself runs from an M.2 SATA SSD. QTS can still boot from the BIOS
boot menu.

**Since 2026-12-04, the boot files are on a Kingston USB stick instead. The boot module is back in its original QTS
state, byte for byte.** Refer to "Moving the boot files to a USB stick" below. Steps 1–5 show how the work was first
done. They are still the reference for the method.

## The problem

After the OMV installation on the M.2 SSD, the BIOS gave no way to boot it:

- **Boot Option** lists only `USB DISK MODULE PMAP` (the QTS boot module) and `UEFI: Built-in EFI Shell`.
- **The EFI Shell sees no SATA disks at all.** Its mapping table lists only `BLK0`–`BLK7`, all on the
  path `USB(0xD,0x0)`: the boot module and its partitions. None of the ten SATA devices (2 × M.2,
  2 × 2.5", 6 × 3.5") appear. Thus there is no `FS0:` to boot from.
- The QNAP shell has no `connect` command, so you cannot load the SATA drivers manually.
- The BIOS (AMI Aptio 2.20.1271) has no setting for CSM, Fast Boot or storage option ROMs. **Advanced**
  has only AMD CBS. Its SATA page covers only the two ports of the chipset.

Conclusion: this BIOS boots only USB devices. Community reports for the TS-x77 series agree.

## The approach

Put the boot loader, the kernel and the initramfs on the boot module, because the BIOS can read it. The kernel
then loads its own SATA drivers and mounts the root file system from the M.2.

| On the boot module (new partitions) | On the M.2 SSD |
|---|---|
| `/boot/efi` (FAT32, 256 MB): GRUB at the UEFI fallback path `\EFI\BOOT\BOOTX64.EFI` | The whole OS: Debian, OMV, Docker, config, logs |
| `/boot` (ext4, 2 GB): kernels and initramfs | |

The boot module had 2.26 GB of unpartitioned space in its extended partition. The two new partitions went
there. The seven QTS partitions and the QTS MBR boot code are unchanged. QTS still boots from its legacy entry.

## Steps

### 1. Install OMV onto the M.2

Boot the OMV 8 ISO from a USB stick (**Save & Exit → Boot Override**). Install OMV onto a
`WDC WDS500G1R0B` (the M.2 SATA SSD). Do not select these items:

- the 870 EVOs
- the 12 TB disks
- the `USB DISK MODULE`
- any `RAID1 device` entries left over from QTS.

When the installer asks to remove the old software RAID, answer **Yes**.

This installation used legacy (MBR) mode and has no EFI partition, because the installer stick booted in
legacy mode. Step 4 corrects this.

### 2. Start the installer in rescue mode

The OMV ISO has no rescue menu entry. Use a kernel parameter to turn on rescue mode:

1. Boot the installer stick. In Boot Override, choose its **`UEFI:`** entry.
2. Highlight **Install** and press `e`.
3. Go to the end of the `linux` line and add `rescue/enable=true`.
4. Press **Ctrl+X**.
5. Answer the questions about language, network and hostname.
6. Pick the root partition of the M.2 (the one partitioned `1, 2, 5`).
7. Select **Execute a shell** in it.

To do the remaining work over SSH from a Mac, run these commands:

```sh
passwd                                  # if the root password isn't known
mount -t devpts devpts /dev/pts         # otherwise SSH says "PTY allocation request failed"
mkdir -p /run/sshd; /usr/sbin/sshd
```

Rescue mode uses the host keys of the installed system. Thus SSH sees the same key later.

### 3. Image the boot module, then add two partitions

First, make a full image. This image is the undo for all the steps below:

```sh
mkdir -p /root/qts-dom-backup
dd if=/dev/sdX of=/root/qts-dom-backup/qts-dom-2026-12-03.img bs=4M
sha256sum /root/qts-dom-backup/qts-dom-2026-12-03.img > /root/qts-dom-backup/qts-dom-2026-12-03.img.sha256
```

`sdX` is the `USB DISK MODULE` (3.8 GB). Device letters change between boots, so check with
`lsblk -o NAME,SIZE,MODEL`. This was the original layout of the boot module:

```
/dev/sdi1 : start=      8, size=   10488, type=83            QTS boot
/dev/sdi2 : start=  10496, size=  481536, type=83, bootable  QTS_BOOT_PART2
/dev/sdi3 : start= 492032, size=  481536, type=83            QTS_BOOT_PART3
/dev/sdi4 : start= 973568, size= 6767872, type=5             extended, ends at 7741440
/dev/sdi5 : start= 973576, size=   16632, type=83
/dev/sdi6 : start= 990216, size=   17400, type=83
/dev/sdi7 : start=1007624, size= 2000376, type=83            ends at 3008000: 2.26 GB free after it
```

Append two logical partitions and let sfdisk find their position. sfdisk rejected explicit start sectors
as "out of range". Do a dry run with `--no-act` first:

```sh
printf 'size=524288, type=ef\ntype=83\n' | \
  sfdisk --wipe never --wipe-partitions never --append /dev/sdX
```

This gave `sdX8` (256 MB, type `ef`, from sector 3010560) and `sdX9` (2 GB, from 3536896). Both are
aligned to 1 MiB. To make sure that nothing else changed, compare the device with the image:

```sh
cmp -l /dev/sdX /root/qts-dom-backup/qts-dom-2026-12-03.img | awk '{print int(($1-1)/512)}' | uniq -c
```

Only three sectors were different: the extended boot record of sdi7 (its link to the next partition) and
the records of the two new partitions. The MBR and all QTS data did not change.

### 4. Move `/boot` and switch GRUB to UEFI

First, run `apt-get update`. A new installation has no package lists. Until you run it, `dosfstools` has
"no installation candidate".

> **Caution:** Do not use `set -e` at the top level of an SSH session. A command that fails then closes
> the session. Use `( set -e; … )` instead.

```sh
apt-get install -y dosfstools
mkfs.vfat -F 32 -n OMVEFI /dev/sdX8
mkfs.ext4 -L omvboot /dev/sdX9
mount /dev/sdX9 /mnt && cp -a /boot/. /mnt/ && umount /mnt
cp /etc/fstab /root/fstab.before-boot-move
mv /boot /root/boot.old-on-m2 && mkdir /boot
cat >> /etc/fstab <<EOF
UUID=$(blkid -s UUID -o value /dev/sdX9) /boot ext4 defaults,noatime 0 2
UUID=$(blkid -s UUID -o value /dev/sdX8) /boot/efi vfat umask=0077 0 1
EOF
mount /boot && mkdir -p /boot/efi && mount /boot/efi

# GRUB for UEFI, always also at the fallback path; never write boot entries to the BIOS
printf 'grub-efi-amd64 grub2/force_efi_extra_removable boolean true\ngrub-efi-amd64 grub2/update_nvram boolean false\n' \
  | debconf-set-selections
apt-get install -y grub-efi-amd64          # replaces grub-pc
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=debian \
  --force-extra-removable --no-nvram
```

Then set `GRUB_TERMINAL=console` in `/etc/default/grub` and run `update-grub`. With the default
graphical terminal, GRUB looks for its font on the root file system (the M.2). The firmware cannot
see the M.2, so GRUB would print "no such device" before the menu. After this, `grep 'search.*<root
UUID>' /boot/grub/grub.cfg` should find nothing. The `root=UUID=` of the kernel still points to the M.2.
This is correct, because at that time Linux has its SATA drivers.

The debconf settings are important for later updates. With them, each `grub-efi-amd64` upgrade installs
again to `\EFI\BOOT\BOOTX64.EFI` and does not change the boot entries of the BIOS.

### 5. Boot it

1. Unmount `/boot/efi` and `/boot`.
2. Leave the rescue shell.
3. Reboot.

The BIOS then shows a new entry:

| BIOS entry | Starts |
|---|---|
| `UEFI: USB DISK MODULE PMAP, Partition 4` | OMV (the BIOS numbers the new partition 4) |
| `USB DISK MODULE PMAP` | QTS (legacy boot, unchanged) |

Set **Boot → Boot Option #1** to the UEFI entry. Keep #2 and #3 disabled, so that gears never goes back
to QTS by itself.

> **Warning:** When the data disks hold ZFS, never let QTS initialise them. QTS sees them as blank.

To boot QTS one time, use **Save & Exit → Boot Override → USB DISK MODULE PMAP**.

The BIOS makes the name of the entry itself. You can try a named entry ("OMV") later with `efibootmgr`,
but QNAP BIOSes may ignore it.

## Moving the boot files to a USB stick (2026-12-04)

The boot module is 7 years old, and it is the QNAP way back to QTS. Thus the boot module was restored, and the
boot files moved to **stick A**: a Kingston DataTraveler 3.0, 115 GB, serial `<STICK_A_SERIAL>`, MBR disk
signature `<MBR_SIG>`. The script is `/root/omv-setup-2026-12-03/bootstick.sh` on gears (its log is next to it).

1. **Image the module as it was**, with the OMV partitions: `/root/qts-dom-backup/dom-with-omvboot-2026-12-04.img`
   (+ `.sha256`). This image is the undo for this move. A copy of the original QTS image is also on a second machine.
2. **Partition stick A** the same as the boot module, because this BIOS already booted that layout. Use MBR.
   Partition 1 is 512 MiB, type `ef` (FAT32, label `OMVEFI_A`). Partition 2 is 2 GiB ext4 (`omvboot-a`).
   The rest of the stick is not used.
3. **Copy `/boot`** with `tar --one-file-system`, so that the files of the ESP are not copied into it. Then change
   the two `/boot` lines in `fstab` to the UUIDs of the stick, and mount. Then run `grub-install --target=x86_64-efi --efi-directory=/boot/efi
   --bootloader-id=debian --force-extra-removable --no-nvram` and `update-grub`.
4. **What to check:** this GRUB is unsigned, so there is no `EFI/debian/grub.cfg` stub. The path to `/boot` is
   built into the `.efi` as `(,msdos2)/grub`: partition 2 of the device that GRUB was loaded from (on the boot
   module, it was `(,msdos9)`). `grub.cfg` must find `/boot` by the UUID of the stick.
5. **Prove that the stick booted, not a fallback:** add a harmless kernel parameter only to the `grub.cfg` of the
   stick. Use `/etc/default/grub.d/zz-bootmarker.cfg` with `GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT
   bootmarker=stickA"`, then run `update-grub`. Reboot and look for the parameter in `/proc/cmdline`. Then delete
   the file and run `update-grub` again.
6. **Restore the module:** `dd` the 2026-12-03 image onto it. Then read it back and compare its sha256 with the
   sha256 of the image (`<QTS_IMG_SHA256>`). At the next boot, the BIOS removed the UEFI entry of the module by itself.
7. **Give the stick a named boot entry:** `efibootmgr -c -d /dev/sdX -p 1 -L "OMV main (stick A)" -l
   '\EFI\debian\grubx64.efi'`. This BIOS keeps named entries and lists them in Setup (tested 2026-12-04).
   `efibootmgr` shows `BootCurrent`, so you can check which entry booted the system.

The boot order since then: **#1 "OMV main (stick A)"**, then the BIOS's own entry `UEFI: KingstonDataTraveler 3.0PMAP,
Partition 1` (the same stick). All other entries are disabled, including `USB DISK MODULE PMAP` (QTS).

**Stick B** (same model, serial `<STICK_B_SERIAL>`) is wiped and kept for the standby system copy. It is not set up yet.

### Traps

- **Identical sticks get identical names.** The BIOS names entries by USB model and partition number
  (`UEFI: KingstonDataTraveler 3.0PMAP, Partition 1`), not by the disk label. Use `efibootmgr -v` (the MBR
  signature) to tell them apart. Use named entries. A different partition number for the ESP also works.
- **A system that boots does not prove which device it booted from.** When the selected entry is broken and all
  other entries are disabled, the firmware still finds any USB device that holds `\EFI\BOOT\BOOTX64.EFI`. Then it
  boots that device. The first test "worked" through that fallback, because #1 was the empty stick B. This is why
  step 5 adds the marker.
- **A FAT-formatted stick with no boot loader still gets a `UEFI:` entry.** This is how the empty stick B became #1.

## Weekly OS image (from 2026-12-04)

openmediavault-backup makes an fsarchiver image every **Sunday at 01:30** (System › Scheduled Tasks, the plugin's
own job). It keeps the last 5 images. It saves them to the `os-backup` shared folder, dataset `tank-bulk/os-backup`.
This folder is root only, mode 700, and not shared over Samba, because the image contains `/etc/shadow` and the
secrets of the stacks.

- **What is in it:** `/` from the M.2 and `/boot` from stick A (two file systems in one `.fsa`). It also has the
  partition table and boot sector of the M.2, `blkid`, the package list, and the plugin's `RESTORE-README.txt` and
  `omv-restore-helper`.
- **What is not in it:** the ESP on stick A, because the plugin looks for an ESP only on the root disk. Thus the
  same job then runs `/usr/local/sbin/gears-esp-backup`. This script saves a tar of `/boot/efi` and the partition
  table of the stick to `os-backup/stick-esp/` (it keeps 8 weeks). You can also make the ESP again with
  `grub-install` (step 3 above).
- **First run:** 2026-12-04, 73 seconds, 6.6 GB.
- **Restore:**
  1. Boot a rescue system.
  2. Partition the target as the saved `.sfdisk` shows.
  3. Run `fsarchiver restfs` for each file system (id 0 = `/`, id 1 = `/boot`).
  4. Put the ESP back from the tar or with `grub-install`.

  The plugin's README, next to the images, has the details.

## After it boots

- `omv-upgrade` installed kernel 7.3.4 (backports) onto `/boot` on the module. The boot menu found it, and
  the system booted with it.
- Next: omv-extras, then `omv-installproxmox 6.17`. This gave the Proxmox kernel 6.17.13-21-pve, with ZFS
  built in. `/boot` has space for several kernels (270 MB used of 2 GB, with three kernels installed).
- On a Proxmox kernel, the QNAP hardware plugin (openmediavault-qnap) needs `gcc`. Install `gcc` first.
  Refer to the issue tracker of the plugin.

## Undo

- **The boot module is already back in its original state** (done 2026-12-04, from `qts-dom-2026-12-03.img`).
  The image is on gears in `/root/qts-dom-backup/` and on a second machine.
- **To boot OMV from the boot module again:**
  1. `dd` `dom-with-omvboot-2026-12-04.img` onto it.
  2. Put `/root/omv-setup-2026-12-03/bootstick/fstab.before` back as `/etc/fstab`.
  3. In the BIOS, pick the `UEFI:` entry of the boot module.
- **Without the image:** QNAP's "NAS Recovery Guide for x86-based NAS" writes a Clonezilla image to the boot
  module again. Then Qfinder Pro updates the firmware.

## Gotchas

- **Device names change on every boot**, and also between the installer, rescue mode and the installed system.
  Identify disks by model, serial or label, never by `sdX`.
- **The installer stick can boot in legacy mode.** It then installs `grub-pc` with no EFI partition. This is
  harmless here, because step 4 replaces it.
- **The flash of the DOM is about 7 years old.** Since 2026-12-04, nothing writes to it: the boot files are on a
  USB stick, with the same layout.
- `avahi-daemon` failed on the first boot. It is not related to booting. Examine it after the OMV configuration
  is applied.
