#!/bin/bash
# module-image.sh: show, save or write back an image of the QNAP boot module (the "DOM").
#
# Run it as root on the NAS, from a running Linux (for example OMV), in the folder that holds the images:
#   bash module-image.sh
#   DRY_RUN=1 bash module-image.sh     # does everything except the write to the module
#
# Each image NAME.img needs NAME.img.sha256 next to it, in sha256sum format ("<sha256>  NAME.img").
# The module is found by its model name. The default is "USB DISK MODULE" (QNAP x86 models); set DOM_MODEL to
# change it. The script stops if it finds no such disk or more than one, or if the module is mounted.
#
# Writes to the module only after you type WRITE, then reads it back and compares the checksum.
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
MODEL=${DOM_MODEL:-USB DISK MODULE}
DRY=${DRY_RUN:-0}

die() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run as root"

# --- the module ---------------------------------------------------------------------------------------------
find_module() {
  local found
  mapfile -t found < <(lsblk -dnpo PATH,MODEL | awk -v m="$MODEL" 'index($0, m) { print $1 }')
  [ "${#found[@]}" -eq 1 ] || die "expected one disk with model \"$MODEL\", found ${#found[@]}"
  DOM=${found[0]}
  DOMSIZE=$(blockdev --getsize64 "$DOM")
  local p
  for p in $(lsblk -nrpo PATH "$DOM"); do
    if findmnt -rn -S "$p" >/dev/null; then die "$p (on the module) is mounted: unmount it first"; fi
  done
}
module_info() { lsblk -dno MODEL,SERIAL,SIZE "$DOM" | tr -s ' '; }

# sha256 of the first N bytes of the module, into MSHA; one read per size, kept for this run
declare -A SUM_CACHE=()
module_sha() {
  local n=$1
  if [ -z "${SUM_CACHE[$n]:-}" ]; then
    echo "  reading the first $n bytes of $DOM ..."
    SUM_CACHE[$n]=$(head -c "$n" "$DOM" | sha256sum | cut -d' ' -f1)
  fi
  MSHA=${SUM_CACHE[$n]}
}

# --- the images ---------------------------------------------------------------------------------------------
list_images() {
  IMGS=()
  local f
  for f in "$DIR"/*.img; do
    [ -e "$f" ] && [ -e "$f.sha256" ] && IMGS+=("$f")
  done
  return 0
}
want_sha() { awk 'NR==1 { print $1 }' "$1.sha256"; }
check_file() { (cd "$DIR" && sha256sum -c "$(basename "$1").sha256"); }

pick_image() {
  [ "${#IMGS[@]}" -gt 0 ] || { echo "No NAME.img with NAME.img.sha256 in $DIR."; return 1; }
  local i
  for i in "${!IMGS[@]}"; do
    printf '  %d) %s  (%s bytes)\n' "$((i + 1))" "$(basename "${IMGS[$i]}")" "$(stat -c %s "${IMGS[$i]}")"
  done
  read -r -p "Image number: " i
  [[ "$i" =~ ^[0-9]+$ ]] && [ "$i" -ge 1 ] && [ "$i" -le "${#IMGS[@]}" ] || { echo "No such image."; return 1; }
  PICK=${IMGS[$((i - 1))]}
}

# --- actions ------------------------------------------------------------------------------------------------
show_module() {
  echo "Module: $DOM  ($(module_info))"
  lsblk -o NAME,SIZE,FSTYPE,LABEL "$DOM"
  local f
  for f in "${IMGS[@]}"; do
    [ "$(stat -c %s "$f")" -le "$DOMSIZE" ] || continue
    module_sha "$(stat -c %s "$f")"
    if [ "$MSHA" = "$(want_sha "$f")" ]; then
      echo "The module holds: $(basename "$f")"
      return
    fi
  done
  echo "The module matches none of the images in $DIR."
}

write_image() {
  pick_image || return
  local f=$PICK size
  size=$(stat -c %s "$f")
  [ "$size" -le "$DOMSIZE" ] || { echo "The image is bigger than the module."; return; }
  echo "Checking the image file ..."
  check_file "$f" || { echo "The image file is damaged. Nothing was written."; return; }
  echo
  echo "WARNING: this replaces the contents of $DOM ($(module_info))"
  echo "         with $(basename "$f"). The module's current contents are lost."
  read -r -p "Type WRITE to continue: " a
  [ "$a" = WRITE ] || { echo "Cancelled. Nothing was written."; return; }
  if [ "$DRY" = 1 ]; then
    echo "DRY RUN: dd if=$f of=$DOM bs=4M conv=fsync oflag=direct status=progress"
    return
  fi
  dd if="$f" of="$DOM" bs=4M conv=fsync oflag=direct status=progress
  sync
  echo 3 > /proc/sys/vm/drop_caches
  blockdev --rereadpt "$DOM" 2>/dev/null || true
  unset 'SUM_CACHE[$size]'
  echo "Reading it back ..."
  module_sha "$size"
  if [ "$MSHA" = "$(want_sha "$f")" ]; then
    echo "OK: the module now holds $(basename "$f")."
  else
    echo "MISMATCH: the module does not match the image. Do not restart. Write it again."
  fi
}

save_module() {
  local out="$DIR/module-$(date +%Y%m%d-%H%M).img" avail
  avail=$(df --output=avail -B1 "$DIR" | tail -1)
  [ "$avail" -gt "$DOMSIZE" ] || { echo "Not enough free space in $DIR."; return; }
  echo "Saving the whole module ($DOMSIZE bytes) to $(basename "$out") ..."
  dd if="$DOM" of="$out" bs=4M conv=fsync status=progress
  local sum
  sum=$(sha256sum "$out" | cut -d' ' -f1)
  echo "$sum  $(basename "$out")" > "$out.sha256"
  unset 'SUM_CACHE[$DOMSIZE]'
  module_sha "$DOMSIZE"
  if [ "$MSHA" = "$sum" ]; then
    echo "OK: saved and checked against a second read of the module."
  else
    echo "WARNING: a second read of the module gives a different checksum. Something writes to it."
  fi
  list_images
}

verify_all() {
  [ "${#IMGS[@]}" -gt 0 ] || { echo "No images."; return; }
  local f
  for f in "${IMGS[@]}"; do check_file "$f" || true; done
}

# --- menu ---------------------------------------------------------------------------------------------------
find_module
list_images
[ "$DRY" = 1 ] && echo "DRY RUN: nothing will be written to the module."
while true; do
  echo
  echo "QNAP boot module: $DOM ($(module_info))   images in: $DIR"
  echo "  1) Show what the module holds now"
  echo "  2) Write an image to the module"
  echo "  3) Save the module to a new image file"
  echo "  4) Check the image files (sha256)"
  echo "  q) Quit"
  read -r -p "Choice: " c
  case "$c" in
    1) show_module ;;
    2) write_image ;;
    3) save_module ;;
    4) verify_all ;;
    q | Q) exit 0 ;;
    *) echo "Choose 1-4 or q." ;;
  esac
done
