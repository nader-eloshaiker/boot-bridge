QNAP boot module images
=======================

This partition (label MODULE_IMG) holds whole-module images of the NAS's internal boot module (the "DOM",
model "USB DISK MODULE"), each with its .sha256:

  qts-dom-<date>.img      the original QNAP QTS module, as it came from QNAP
  refind-dom-<date>.img   rEFInd + EDK2 AHCI drivers, boots Linux from the internal SATA disks

Partition 1 of this stick (REFIND_A) is the backup rEFInd boot stick: the same files as the module.

Write an image back with the menu script (as root, on the NAS, from a running Linux):
  1. Mount this partition, for example:  mount -o ro LABEL=MODULE_IMG /mnt   (read-only is enough for a write)
  2. Run:                                  cd /mnt && bash module-image.sh
  3. Pick 1 to see what the module holds now, 2 to write an image (type WRITE to confirm). The script reads the
     module back and compares the checksum.
  4. Unmount:                              cd / && umount /mnt
  (To save the module as a new image with menu 3, mount the partition read-write.)

Without the script (find the module by its model, never guess sdX):
  lsblk -o NAME,SIZE,MODEL                                    # MODEL "USB DISK MODULE"
  sha256sum -c NAME.img.sha256
  dd if=NAME.img of=/dev/sdX bs=4M conv=fsync status=progress
  head -c $(stat -c %s NAME.img) /dev/sdX | sha256sum          # must match NAME.img.sha256

After a write, in the BIOS:
  - QTS image:    boot the module's legacy entry ("USB DISK MODULE ..."). Legacy boot must be on.
  - rEFInd image: boot the module's UEFI entry, as Boot Option #1.

WARNING: QTS sees Linux data disks (ZFS, ext4, ...) as blank. Never let it initialise them.
Without these images: QNAP's "NAS Recovery Guide for x86-based NAS" (Clonezilla image + Qfinder Pro).
