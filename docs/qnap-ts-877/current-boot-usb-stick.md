# Booting OpenMediaVault on a QNAP TS-877

How gears (QNAP TS-877) was made to boot OpenMediaVault 8 after QTS, done on 2026-12-03. The TS-877's BIOS
can't boot from any SATA disk, so OMV's boot files live on QNAP's internal USB boot module (the "DOM"),
next to QTS, while OMV itself runs from an M.2 SATA SSD. QTS stays bootable from the BIOS boot menu.

**Since 2026-12-04 the boot files are on a Kingston USB stick instead, and the boot module is back to its
original QTS state, byte for byte.** See "Moving the boot files to a USB stick" below. Steps 1–5 are how it was
first done, and still the reference for the method.

## The problem

After installing OMV onto the M.2 SSD, the BIOS offered no way to boot it:

- **Boot Option** lists only `USB DISK MODULE PMAP` (the QTS boot module) and `UEFI: Built-in EFI Shell`.
- **The EFI Shell sees no SATA disks at all.** Its mapping table lists only `BLK0`–`BLK7`, all on the
  path `USB(0xD,0x0)`: the boot module and its partitions. None of the ten SATA devices (2 × M.2,
  2 × 2.5", 6 × 3.5") appear, so there is no `FS0:` to boot from.
- QNAP's shell has no `connect` command, so the SATA drivers can't be loaded by hand.
- The BIOS (AMI Aptio 2.20.1271) has no CSM, Fast Boot or storage option ROM setting. **Advanced**
  only has AMD CBS, and its SATA page covers just the chipset's two ports.

Conclusion: this BIOS only boots USB devices. Community reports for the TS-x77 series agree.

## The approach

Put the boot loader, kernel and initramfs on the boot module, which the BIOS can read. The kernel
then loads its own SATA drivers and mounts the root file system from the M.2.

| On the boot module (new partitions) | On the M.2 SSD |
|---|---|
| `/boot/efi` (FAT32, 256 MB): GRUB at the UEFI fallback path `\EFI\BOOT\BOOTX64.EFI` | The whole OS: Debian, OMV, Docker, config, logs |
| `/boot` (ext4, 2 GB): kernels and initramfs | |

The module had 2.26 GB unpartitioned inside its extended partition, so the two new partitions were
added there. QTS's seven partitions and its MBR boot code are unchanged, and QTS still boots from
its legacy entry.

## Steps

### 1. Install OMV onto the M.2

Boot the OMV 8 ISO from a USB stick (**Save & Exit → Boot Override**) and install onto a
`WDC WDS500G1R0B` (the M.2 SATA SSD). Don't select the 870 EVOs, the 12 TB disks, the
`USB DISK MODULE` or any `RAID1 device` entries left over from QTS. Answer **Yes** when asked to
remove the old software RAID.

This install ended up in legacy (MBR) mode with no EFI partition. The installer stick had booted in
legacy mode. That's fixed in step 4.

### 2. Start the installer in rescue mode

The OMV ISO has no rescue menu entry. Turn it on with a kernel parameter:

1. Boot the installer stick and choose its **`UEFI:`** entry in Boot Override.
2. Highlight **Install**, press `e`, go to the end of the `linux` line and add `rescue/enable=true`.
3. Press **Ctrl+X**, answer the language, network and hostname questions, then pick the M.2's root
   partition (the one partitioned `1, 2, 5`) and **Execute a shell** in it.

To drive the rest over SSH from a Mac:

```sh
passwd                                  # if the root password isn't known
mount -t devpts devpts /dev/pts         # otherwise SSH says "PTY allocation request failed"
mkdir -p /run/sshd; /usr/sbin/sshd
```

Rescue mode uses the installed system's host keys, so SSH sees the same key afterwards.

### 3. Image the boot module, then add two partitions

Take a full image first. It's the undo for everything below:

```sh
mkdir -p /root/qts-dom-backup
dd if=/dev/sdX of=/root/qts-dom-backup/qts-dom-2026-12-03.img bs=4M
sha256sum /root/qts-dom-backup/qts-dom-2026-12-03.img > /root/qts-dom-backup/qts-dom-2026-12-03.img.sha256
```

`sdX` is the `USB DISK MODULE` (3.8 GB). Device letters change between boots, so check with
`lsblk -o NAME,SIZE,MODEL`. The module's original layout:

```
/dev/sdi1 : start=      8, size=   10488, type=83            QTS boot
/dev/sdi2 : start=  10496, size=  481536, type=83, bootable  QTS_BOOT_PART2
/dev/sdi3 : start= 492032, size=  481536, type=83            QTS_BOOT_PART3
/dev/sdi4 : start= 973568, size= 6767872, type=5             extended, ends at 7741440
/dev/sdi5 : start= 973576, size=   16632, type=83
/dev/sdi6 : start= 990216, size=   17400, type=83
/dev/sdi7 : start=1007624, size= 2000376, type=83            ends at 3008000: 2.26 GB free after it
```

Append two logical partitions and let sfdisk place them. Giving explicit start sectors was rejected
as "out of range". Dry-run first with `--no-act`:

```sh
printf 'size=524288, type=ef\ntype=83\n' | \
  sfdisk --wipe never --wipe-partitions never --append /dev/sdX
```

This gave `sdX8` (256 MB, type `ef`, from sector 3010560) and `sdX9` (2 GB, from 3536896), both
aligned to 1 MiB. To check nothing else changed, compare with the image:

```sh
cmp -l /dev/sdX /root/qts-dom-backup/qts-dom-2026-12-03.img | awk '{print int(($1-1)/512)}' | uniq -c
```

Only three sectors differed: sdi7's extended boot record (its link to the next partition) and the
two new partitions' records. The MBR and all QTS data were untouched.

### 4. Move `/boot` and switch GRUB to UEFI

Run `apt-get update` first: a fresh install has no package lists, so `dosfstools` has "no
installation candidate" until you do. Don't use `set -e` at the top level of an SSH session. A
failing command then closes the session. Use `( set -e; … )`.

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
graphical terminal, GRUB looks for its font on the root file system (the M.2). The firmware can't
see the M.2, so GRUB would print "no such device" before the menu. Afterwards, `grep 'search.*<root
UUID>' /boot/grub/grub.cfg` should find nothing. The kernel's `root=UUID=` still points at the M.2,
which is correct: by then Linux has its SATA drivers.

The debconf settings matter for later updates: each `grub-efi-amd64` upgrade then reinstalls to
`\EFI\BOOT\BOOTX64.EFI` without touching the BIOS's boot entries.

### 5. Boot it

Unmount `/boot/efi` and `/boot`, leave the rescue shell and reboot. In the BIOS a new entry appears:

| BIOS entry | Starts |
|---|---|
| `UEFI: USB DISK MODULE PMAP, Partition 4` | OMV (the BIOS numbers the new partition 4) |
| `USB DISK MODULE PMAP` | QTS (legacy boot, unchanged) |

Set **Boot → Boot Option #1** to the UEFI entry and leave #2 and #3 disabled, so gears never falls
back to QTS on its own. For a one-off QTS boot, use **Save & Exit → Boot Override → USB DISK MODULE
PMAP**. **Once the data disks hold ZFS, never let QTS initialise them:** it sees them as blank.

The BIOS makes up the entry's name. A named entry ("OMV") could be tried later with `efibootmgr`,
but QNAP BIOSes may ignore it.

## Moving the boot files to a USB stick (2026-12-04)

The boot module is 7 years old and is QNAP's way back to QTS, so it was restored and the boot files moved to
**stick A**: a Kingston DataTraveler 3.0, 115 GB, serial `<STICK_A_SERIAL>`, MBR disk signature `<MBR_SIG>`. Script:
`/root/omv-setup-2026-12-03/bootstick.sh` on gears (log beside it).

1. **Image the module as it was**, with the OMV partitions: `/root/qts-dom-backup/dom-with-omvboot-2026-12-04.img`
   (+ `.sha256`). That's the undo for this move. The original QTS image is also on a second machine, in `a second machine`.
2. **Partition stick A** the way the module was, since this BIOS already booted that: MBR, partition 1 is 512 MiB
   type `ef` (FAT32, label `OMVEFI_A`), partition 2 is 2 GiB ext4 (`omvboot-a`). The rest of the stick is unused.
3. **Copy `/boot`** with `tar --one-file-system` (so the ESP's files aren't copied into it), switch the two `/boot`
   lines in `fstab` to the stick's UUIDs, mount, then `grub-install --target=x86_64-efi --efi-directory=/boot/efi
   --bootloader-id=debian --force-extra-removable --no-nvram` and `update-grub`.
4. **What to check:** this GRUB is unsigned, so there's no `EFI/debian/grub.cfg` stub. The path to `/boot` is built
   into the `.efi` as `(,msdos2)/grub`: partition 2 of the device GRUB was loaded from (on the module it was
   `(,msdos9)`). `grub.cfg` must find `/boot` by the stick's UUID.
5. **Prove the stick booted, not a fallback:** add a harmless kernel parameter to the stick's `grub.cfg` only
   (`/etc/default/grub.d/zz-bootmarker.cfg` with `GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT
   bootmarker=stickA"`, then `update-grub`), reboot, look for it in `/proc/cmdline`, then delete the file and run
   `update-grub` again.
6. **Restore the module:** `dd` the 2026-12-03 image onto it, then read it back and compare its sha256 with the
   image's (`<QTS_IMG_SHA256>`). The BIOS dropped the module's UEFI entry by itself at the next start.
7. **Give the stick a named boot entry:** `efibootmgr -c -d /dev/sdX -p 1 -L "OMV main (stick A)" -l
   '\EFI\debian\grubx64.efi'`. This BIOS keeps named entries and lists them in Setup (tested 2026-12-04).
   `efibootmgr` shows `BootCurrent`, so you can check which entry started the system.

Boot order since then: **#1 "OMV main (stick A)"**, then the BIOS's own `UEFI: KingstonDataTraveler 3.0PMAP,
Partition 1` (the same stick). Everything else is disabled, including `USB DISK MODULE PMAP` (QTS).

**Stick B** (same model, serial `<STICK_B_SERIAL>`) is wiped and kept for the standby system copy. It's not set up yet.

### Traps

- **Identical sticks get identical names.** The BIOS names entries by USB model and partition number
  (`UEFI: KingstonDataTraveler 3.0PMAP, Partition 1`), not by the disk label. Tell them apart with `efibootmgr -v`
  (the MBR signature) and use named entries. A different partition number for the ESP also works.
- **A booting system doesn't prove which device booted.** With the chosen entry broken and everything else
  disabled, the firmware still finds any USB device holding `\EFI\BOOT\BOOTX64.EFI` and starts it. The first test
  "worked" through that fallback because #1 was the empty stick B. Hence the marker in step 5.
- **A FAT-formatted stick with no boot loader still gets a `UEFI:` entry**, which is how the empty stick B ended
  up as #1.

## Weekly OS image (from 2026-12-04)

openmediavault-backup makes an fsarchiver image every **Sunday at 01:30** (System › Scheduled Tasks, the plugin's
own job). It keeps the last 5 and is saved to the `os-backup` shared folder, dataset `tank-bulk/os-backup` (root
only, mode 700, not shared over Samba, because the image contains `/etc/shadow` and the stacks' secrets).

- **What's in it:** `/` from the M.2 and `/boot` from stick A (two filesystems in one `.fsa`), plus the M.2's
  partition table, boot sector, `blkid`, the package list and the plugin's `RESTORE-README.txt` and
  `omv-restore-helper`.
- **Not in it:** the ESP on stick A, because the plugin only looks for one on the root disk. So the same job then
  runs `/usr/local/sbin/gears-esp-backup`, which saves a tar of `/boot/efi` and the stick's partition table to
  `os-backup/stick-esp/` (8 weeks kept). The ESP can also be recreated with `grub-install` (step 3 above).
- **First run:** 2026-12-04, 73 seconds, 6.6 GB.
- **Restore:** boot a rescue system, partition the target like the saved `.sfdisk`, then `fsarchiver restfs` each
  filesystem (id 0 = `/`, id 1 = `/boot`), then put the ESP back from the tar or with `grub-install`. The plugin's
  README beside the images has the details.

## After it boots

- `omv-upgrade` installed kernel 7.3.4 (backports) onto `/boot` on the module. The boot menu picked it
  up and it booted.
- omv-extras, then `omv-installproxmox 6.17`: Proxmox kernel 6.17.13-21-pve, with ZFS built in. `/boot`
  has room for several kernels (270 MB used of 2 GB with three installed).
- The QNAP hardware plugin (openmediavault-qnap) needs `gcc` installed first on a Proxmox kernel. See
  the plugin's issue tracker.

## Undo

- **The boot module is already back to its original state** (done 2026-12-04, from `qts-dom-2026-12-03.img`).
  The image is on gears in `/root/qts-dom-backup/` and on a second machine.
- **To go back to booting OMV from the module:** `dd` `dom-with-omvboot-2026-12-04.img` onto it, put
  `/root/omv-setup-2026-12-03/bootstick/fstab.before` back as `/etc/fstab`, and pick the module's `UEFI:` entry in
  the BIOS.
- **Without the image:** QNAP's "NAS Recovery Guide for x86-based NAS" rewrites the module with a
  Clonezilla image, then Qfinder Pro updates the firmware.

## Gotchas

- **Device names change on every boot**, and between the installer, rescue mode and the installed system.
  Identify disks by model, serial or label, never by `sdX`.
- **The installer stick may boot in legacy mode**, which installs `grub-pc` with no EFI partition.
  Harmless here, because step 4 replaces it.
- **The DOM's flash is about 7 years old.** Since 2026-12-04 nothing writes to it: the boot files are on a USB
  stick, using the same layout.
- `avahi-daemon` failed on first boot. It's unrelated to booting; look at it once OMV's configuration is
  applied.
