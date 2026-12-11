QNAP boot module images
=======================

This partition (label MODULE_IMG) holds images of the full internal boot module of the NAS (the "DOM", model
"USB DISK MODULE"). Each image has a .sha256 file:

  qts-dom-<date>.img      the original QTS boot module, as it came from QNAP
  refind-dom-<date>.img   rEFInd and the EDK2 AHCI drivers; starts Linux from the internal SATA disks

WARNING: A write to the boot module replaces all of its contents. Use only images of this NAS. There is no
         warranty. A mistake can make the NAS unable to start. Keep a saved QTS image of the boot module.

Partition 1 of this stick (REFIND_A) is the spare rEFInd boot stick. It has the same files as the boot module.

Write an image to the boot module with the menu script. Do these steps as root on the NAS, in a Linux system:
  1. Mount this partition read-only:   mount -o ro LABEL=MODULE_IMG /mnt
     (Read-only is sufficient to write an image. To save the boot module as a new image with choice 3,
     mount the partition read-write.)
  2. Start the script:                 cd /mnt && bash module-image.sh
  3. Select 1 to see which image the boot module holds now.
  4. Select 2 to write an image. Type WRITE to confirm. The script reads the boot module again and compares
     the checksum.
  5. Unmount the partition:            cd / && umount /mnt

Without the script (find the boot module by its model; do not guess sdX):
  lsblk -o NAME,SIZE,MODEL                                    # MODEL "USB DISK MODULE"
  sha256sum -c NAME.img.sha256
  dd if=NAME.img of=/dev/sdX bs=4M conv=fsync status=progress
  head -c $(stat -c %s NAME.img) /dev/sdX | sha256sum          # must be the same as NAME.img.sha256

WARNING: QTS sees Linux data disks (ZFS, ext4 and others) as empty. Before you start QTS, remove the data disks
         that you want to keep.

After you write an image, do this in the BIOS:
  - QTS image:    start the legacy entry of the boot module ("USB DISK MODULE ..."). Legacy boot must be on.
  - rEFInd image: start the UEFI entry of the boot module, as Boot Option #1.

Without these images, use the "NAS Recovery Guide for x86-based NAS" of QNAP (Clonezilla image and
Qfinder Pro).
