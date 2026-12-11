#!/bin/bash
# Step 4, parts 1-2 of docs/qnap-ts-877/boot-module-plan.md, from the shell (the owner is away from the desk):
#   wipe the standby M.2 (found by serial), Resume, dry run, then "Clone now" as a detached systemd unit.
# Shell equivalents from the openmediavault-standbysystemdisk session. No restart. Writes only the standby M.2.
set -euo pipefail
W=/root/dom-boot-2026-12-10
exec > >(tee -a "$W/step4.log") 2>&1
echo "== start $(date)"
D=$(lsblk -dnpo PATH,SERIAL | awk '$2=="<STANDBY_M2_SERIAL>"{print $1}')
[ -n "$D" ] || { echo "standby M.2 not found"; exit 1; }
[ "$(findmnt -no SOURCE /)" != "${D}2" ] && [ "$(findmnt -no SOURCE /)" = "$(lsblk -dnpo PATH,SERIAL | awk '$2=="<MAIN_M2_SERIAL>"{print $1}')2" ] \
  || { echo "/ is not on the main M.2: stop"; exit 1; }
for p in $(lsblk -nrpo PATH "$D"); do
  if findmnt -rn -S "$p" >/dev/null || swapon --show=NAME --noheadings | grep -qx "$p"; then echo "$p is in use: stop"; exit 1; fi
  [ -z "$(ls -A /sys/class/block/${p#/dev/}/holders 2>/dev/null)" ] || { echo "$p has holders: stop"; exit 1; }
done
swapon --show=NAME --noheadings | grep -q . || { echo "main's swap is not active: stop"; exit 1; }
echo "standby M.2: $D"
sfdisk -d "$D" | tee "$W/sdd.sfdisk.before"

# 1. wipe
wipefs -a "$D"[0-9]*
wipefs -a "$D"
udevadm settle
lsblk -o NAME,SIZE,FSTYPE,LABEL "$D"
[ -z "$(lsblk -nrpo PATH "$D" | sed 1d)" ] || { echo "partitions still visible"; exit 1; }

# 2. resume, dry run, copy (detached, so an SSH drop doesn't stop it)
omv-standbysystemdisk resume
cat /var/lib/openmediavault-standbysystemdisk/pause.json; echo
os-clone --trigger manual --dry-run
systemctl reset-failed standby-copy-now 2>/dev/null || true
systemd-run --unit=standby-copy-now /usr/sbin/omv-standbysystemdisk run clone
echo "copy started: journalctl -fu standby-copy-now"
echo "== done $(date)"
