#!/bin/bash
# Read-only: did QTS boot from the module on 2026-12-07, and did it touch any disk?
# Nothing here writes to a disk. debugfs opens read-only by default; dumpe2fs -h only reads.
set -u
W=/root/dom-boot-2026-12-10
OUT=$W/check-qts-boot.log
exec > "$OUT" 2>&1
export SYSTEMD_PAGER= PAGER=cat
echo "== $(date)"

echo "== boots around 2026-12-07"
journalctl --list-boots --no-pager | awk '$0 ~ /2026-12-0[6-8]/ || NR==1'

echo "== disks"
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL,MODEL,SERIAL
echo "== any md / QNAP signatures?"
lsblk -rno NAME,FSTYPE | awk '$2=="linux_raid_member"' ; cat /proc/mdstat

echo "== zpool status -x"; zpool status -x
for p in $(zpool list -Ho name); do
  echo "== zpool history $p (2026-12-06..08, with internal events)"
  zpool history -il "$p" | grep -E '^2026-12-0[6-8]' | grep -vE 'snapshot|destroy .*@|hold|release' | tail -40
done

echo "== ext4 superblocks (last mount / write)"
for d in $(lsblk -rnpo PATH,FSTYPE | awk '$2=="ext4"||$2=="ext2"||$2=="ext3"{print $1}'); do
  echo "-- $d"
  dumpe2fs -h "$d" 2>/dev/null | grep -E '^(Filesystem volume name|Last mounted on|Last mount time|Last write time|Mount count|Last checked)'
done

echo "== the module"
DOM=$(lsblk -dnpo PATH,MODEL | awk '/USB DISK MODULE/{print $1}')
echo "DOM=$DOM"
lsblk -o NAME,SIZE,FSTYPE,LABEL "$DOM"
echo "-- which file holds block 3347 of ${DOM}1?"
debugfs -R "icheck 3347" "${DOM}1"
INO=$(debugfs -R "icheck 3347" "${DOM}1" 2>/dev/null | awk 'NR>1 && $2 ~ /^[0-9]+$/{print $2}')
[ -n "$INO" ] && debugfs -R "ncheck $INO" "${DOM}1" && debugfs -R "stat <$INO>" "${DOM}1" | head -20
echo "-- the changed byte in context (sector list)"
cat $W/dom-diff-sectors.txt
echo "== FAT volumes: top-level names (look for QTS leftovers like .@__thumb)"
for d in $(lsblk -rnpo PATH,FSTYPE | awk '$2=="vfat"||$2=="exfat"{print $1}'); do
  echo "-- $d $(blkid -s LABEL -o value "$d")"
  mp=$(findmnt -rno TARGET "$d" | head -1)
  if [ -n "$mp" ]; then ls -la "$mp"; else echo "(not mounted, skipped)"; fi
done
echo "== done"
