# Install guide

This guide sets up Boot Bridge on an x86 QNAP NAS whose firmware has no SATA driver. In the end, the NAS boots
from rEFInd on its internal USB boot module, and rEFInd starts the OS on a SATA disk or M.2 SSD.

> **Tested on a TS-877 only.** Other models should work the same way, but nobody has tested them yet. You can make
> your NAS unbootable and lose data. Read each step before you do it, and keep the image of your boot module
> (step 4) safe: it is your way back to QTS.

Every command runs as root on the NAS, in a Linux system that already runs there (for example a live USB
system, or the OS you want to boot). Commands that write to a disk are marked **writes**.

## Conventions

- `<MODULE>` is the QNAP boot module, for example `/dev/sdX`. `<STICK>` is a USB stick. Device names change
  between boots, so look them up each time, by model and serial:

  ```sh
  lsblk -o NAME,SIZE,TRAN,MODEL,SERIAL,LABEL
  ```

  On most models the boot module shows as `USB DISK MODULE`, 4–8 GB.
- Never mount the boot module while you work on it, and never put it in `/etc/fstab`.

## 1. Check that your firmware has the problem

You need a spare USB stick (any size). This step **writes** to the stick only.

1. Get rEFInd without installing it. Debian's package runs a setup that changes boot entries, so only unpack it:

   ```sh
   mkdir -p /root/bootbridge && cd /root/bootbridge
   apt-get download refind
   dpkg-deb -x refind_*.deb refind-pkg
   R=refind-pkg/usr/share/refind/refind
   ```

2. Make the stick: one FAT32 partition with rEFInd at the removable-media path (**writes** to `<STICK>`):

   ```sh
   wipefs -a <STICK>
   printf 'label: dos\nstart=2048, size=1048576, type=ef\n' | sfdisk <STICK>
   mkfs.vfat -F 32 -n BOOTTEST <STICK>1
   mount <STICK>1 /mnt
   mkdir -p /mnt/EFI/BOOT/drivers_x64
   cp $R/refind_x64.efi /mnt/EFI/BOOT/BOOTX64.EFI
   cp -r $R/icons /mnt/EFI/BOOT/
   printf 'timeout 0\nlog_level 1\ntextonly\nscanfor internal,external\n' > /mnt/EFI/BOOT/refind.conf
   umount /mnt
   ```

3. Boot the stick: pick it in the BIOS boot menu, or set it as the next boot with `efibootmgr -n`.
4. In rEFInd, pick "Reboot Computer", and boot your Linux system again.
5. Mount the stick and read `EFI/BOOT/refind.log`. Look at the volumes rEFInd lists.

If only USB volumes are listed, the firmware has no SATA driver: go on with step 2. If your SATA disks are listed,
your firmware can already read them, and you may not need Boot Bridge at all.

## 2. Build the SATA drivers

`scripts/build/edk2-build.sh` builds `AtaAtapiPassThruDxe.efi` and `AtaBusDxe.efi` from Debian's `edk2` source
package, in a `debian:trixie` container. Docker is the only thing it needs on the build machine, which can be
any x86-64 Linux or Mac:

```sh
cd scripts/build
docker run --rm -v "$PWD":/work debian:trixie bash /work/edk2-build.sh
```

The drivers land in `out/`, with `SHA256SUMS` and `build-info.txt`. The build replaces EDK2's empty timer
library with `StallTimerLib`; without it, the drivers print ASSERT messages and the boot is slow (see
[the TS-877 test log](qnap-ts-877/test-log-2026-12.md), test 6).

For **NVMe** M.2 SSDs you need EDK2's `NvmExpressDxe` instead. Add it to the build script; this is not tested.

## 3. Prepare the OS and test with the stick

The OS on the SATA disk must be a normal UEFI install on **one disk**: its own EFI system partition (ESP) with
GRUB, and `/boot` on the root file system. Give the ESP a clear label; this guide uses `OS_EFI`.

1. Put the drivers on the test stick, in `EFI/BOOT/drivers_x64/` (**writes** to the stick).
2. Put the Boot Bridge theme on it: copy `config/theme/bootbridge/` to `EFI/BOOT/themes/bootbridge/`.
3. Copy `config/refind.conf` to `EFI/BOOT/refind.conf`. Change `default_selection "OMV_EFI"` to your ESP label.
   For the test, set `timeout 10` and `log_level 1`.
4. Boot the stick. rEFInd must show your OS's GRUB as an entry, and start it after the timeout.
5. In the OS, check that `/proc/cmdline` and `findmnt /` show the SATA disk.

Do not continue until this works. The stick is now a working boot device. Keep it as a spare.

## 4. Image the boot module

Save the whole module before you change anything. This step only reads the module.

```sh
dd if=<MODULE> of=/root/bootbridge/qts-module.img bs=4M iflag=direct status=progress
sha256sum /root/bootbridge/qts-module.img > /root/bootbridge/qts-module.img.sha256
```

Read the module a second time and compare the checksum: it must be the same. Copy the image and its `.sha256`
to a second machine. `scripts/module-image/module-image.sh` (choice 3) does the same with checks.

## 5. Build the rEFInd module image

Build the new module contents as a file first, the full size of the module. The zeros in it also remove the
QTS boot loader in the first sectors, so no legacy entry can start it again.

```sh
cd /root/bootbridge
SIZE=$(blockdev --getsize64 <MODULE>)
head -c "$SIZE" /dev/zero > bootbridge-module.img     # exactly the module's size, all zeros
LOOP=$(losetup -fP --show bootbridge-module.img)
printf 'label: dos\nstart=2048, size=524288, type=ef\n' | sfdisk "$LOOP"
mkfs.vfat -F 32 -n BOOTBRIDGE "${LOOP}p1"
mount "${LOOP}p1" /mnt
cp -r <the EFI folder from your tested stick> /mnt/     # EFI/BOOT/ with rEFInd, drivers, theme, refind.conf
```

In the copy on the module image, set `timeout 5` and `log_level 0` in `refind.conf`, so rEFInd never writes to
the module. Then:

```sh
umount /mnt
losetup -d "$LOOP"
sha256sum bootbridge-module.img > bootbridge-module.img.sha256
```

## 6. Write the module

> **Caution:** this replaces QTS on the boot module. You need the image from step 4 to put QTS back.

`scripts/module-image/module-image.sh` writes the image and reads it back. Put it in the same folder as the two
images and their `.sha256` files, then:

```sh
bash module-image.sh      # choice 2, pick bootbridge-module.img, type WRITE
```

The script finds the module by its model name, stops if anything on it is mounted, checks the image file, writes
it, and compares the module with the image. Choice 1 later shows which image the module holds.

## 7. Set the firmware boot entries

```sh
efibootmgr -c -d <MODULE> -p 1 -L "Boot Bridge" -l '\EFI\BOOT\BOOTX64.EFI'
efibootmgr        # the new entry is first; note its number
```

Put the new entry first and your spare stick second (`efibootmgr -o`). Delete old entries that point at disks
the firmware can't read (`efibootmgr -B -b <number>`). In the BIOS, disable the module's legacy (non-UEFI)
entry. The firmware may add entries again for USB sticks that are plugged in; they are harmless when they come
after the Boot Bridge entry.

## 8. Restart and check

Restart without the test stick. rEFInd shows the Boot Bridge screen for 5 seconds, then starts your OS. Check:

```sh
efibootmgr | head -1      # BootCurrent = the Boot Bridge entry
findmnt /                 # the SATA disk
```

## Put QTS back

Write the image from step 4 to the module with `module-image.sh` (choice 2), then restart. QTS checks its data
disks at the next start. **QTS sees disks with other file systems (for example ZFS or ext4 from Linux) as empty:**
remove disks that hold data you want to keep before QTS starts.

## Options

- **A spare boot stick.** Keep a USB stick with the same `EFI/BOOT/` folder as the module, second in the boot
  order. If the module fails, the firmware starts the stick instead.
- **A standby system disk.** With a second SATA disk that holds a copy of the OS on its own ESP, rEFInd lists
  both. If the main disk is gone, its entry is gone too, and rEFInd starts the first remaining entry. The
  TS-877 case study does this with an OpenMediaVault plugin that copies the system disk.
- **Text mode.** For a plain text menu, remove the `include` line from `refind.conf` and add `textonly`.
- **Later changes.** Change the spare stick first and boot from it. Then build a new module image, write it with
  `module-image.sh`, and keep its checksum.
