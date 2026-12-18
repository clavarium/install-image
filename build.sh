#!/bin/bash
# Builds clavarium-install.img: Ubuntu's mini ISO 26.04, made to install Ubuntu
# Server 26.04 then Clavarium by itself, plus a small FAT partition CLAVARIUM holding
# the settings (clavarium/settings.json, 4096 bytes at a fixed offset; see README).
#
#   ./build.sh [--settings FILE] [--serial] [--out PATH]
#
#   --settings FILE  start from these settings instead of the empty defaults
#   --serial         also use the serial port as the console (for tests in a VM)
#   --out PATH       default /var/tmp/clavarium-install.img
#
# Idempotent: downloads are cached in /var/tmp/clav-img/dl and checked each time.
set -euo pipefail

MINI_DIR=https://cdimage.ubuntu.com/ubuntu-mini-iso/releases/26.04.1/release
MINI=ubuntu-mini-iso-26.04.1-mini-iso-amd64.iso
CACHE=/var/tmp/clav-img/dl
WORK=/var/tmp/clav-img/build
OUT=/var/tmp/clavarium-install.img
SETTINGS=""; SERIAL=""
SETTINGS_SIZE=4096
BASIC_DATA=ebd0a0a2-b9e5-4433-87c0-68b6b72699c7   # GPT "Microsoft basic data" (FAT)

while [ $# -gt 0 ]; do
    case $1 in
        --settings) SETTINGS=$(realpath "$2"); shift 2 ;;
        --serial) SERIAL=1; shift ;;
        --out) OUT=$2; shift 2 ;;
        *) echo "usage: $0 [--settings FILE] [--serial] [--out PATH]" >&2; exit 64 ;;
    esac
done

cd "$(dirname "$0")"
need=()
for t in xorriso:xorriso mcopy:mtools mkfs.vfat:dosfstools cpio:cpio sgdisk:gdisk gpgv:gpgv; do
    command -v "${t%%:*}" >/dev/null || need+=("${t#*:}")
done
[ ${#need[@]} -eq 0 ] || sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${need[@]}"

# 1. The mini ISO, checked: signature of SHA256SUMS (Ubuntu's CD image key), then the sum.
mkdir -p "$CACHE"
for f in SHA256SUMS SHA256SUMS.gpg; do curl -fsSL "$MINI_DIR/$f" -o "$CACHE/$f"; done
gpgv --keyring /usr/share/keyrings/ubuntu-archive-keyring.gpg "$CACHE/SHA256SUMS.gpg" "$CACHE/SHA256SUMS" 2>/dev/null \
    || { echo "SHA256SUMS: bad signature" >&2; exit 1; }
check() { (cd "$CACHE" && grep " \*$MINI\$" SHA256SUMS | sha256sum -c --quiet -); }
check 2>/dev/null || { curl -fL "$MINI_DIR/$MINI" -o "$CACHE/$MINI"; check; }

rm -rf "$WORK"; mkdir -p "$WORK/ovl/scripts/casper-premount" "$WORK/cidata"

# 2. The initrd: the mini ISO's, plus a last archive that replaces the ISO chooser.
xorriso -osirrox on -indev "$CACHE/$MINI" -extract /casper/initrd "$WORK/initrd.orig" \
    -extract /md5sum.txt "$WORK/md5sum.txt" >/dev/null 2>&1
chmod u+w "$WORK/initrd.orig" "$WORK/md5sum.txt"
install -m 0755 initrd/30mini-iso-menu "$WORK/ovl/scripts/casper-premount/30mini-iso-menu"
install -d "$WORK/ovl/clavarium/i18n"      # the stick's translations, for the boot step
install -m 0644 cidata/clavarium/i18n/*.sh "$WORK/ovl/clavarium/i18n/"
(cd "$WORK/ovl" && find . | LC_ALL=C sort | cpio -o -H newc --owner=0:0 --quiet) > "$WORK/overlay.cpio"
cp "$WORK/initrd.orig" "$WORK/initrd"
pad=$(( (512 - $(stat -c %s "$WORK/initrd") % 512) % 512 ))
head -c "$pad" /dev/zero >> "$WORK/initrd"        # archives start aligned
cat "$WORK/overlay.cpio" >> "$WORK/initrd"
sed -i "s#^[0-9a-f]*  \./casper/initrd\$#$(md5sum < "$WORK/initrd" | cut -d' ' -f1)  ./casper/initrd#" "$WORK/md5sum.txt"

# 3. The boot menu: one entry, chosen by itself.
if [ -n "$SERIAL" ]; then
    CONSOLE="console=tty0 console=ttyS0,115200n8"
    TERM_CFG=$'serial --unit=0 --speed=115200\nterminal_input console serial\nterminal_output console serial'
else
    CONSOLE=""; TERM_CFG=""
fi
cat > "$WORK/grub.cfg" <<EOF
set timeout=5
$TERM_CFG
loadfont unicode
set menu_color_normal=white/black
set menu_color_highlight=black/light-gray

menuentry "Install Clavarium (Ubuntu Server 26.04)" {
    set gfxpayload=keep
    linux  /casper/vmlinuz iso-chooser-menu ip=dhcp $CONSOLE ---
    initrd /casper/initrd
}
EOF

# 4. The settings: JSON (settings-v1.schema.json), exactly SETTINGS_SIZE bytes, space-padded.
if [ -n "$SETTINGS" ]; then
    cp "$SETTINGS" "$WORK/settings.json"
else
    cat > "$WORK/settings.json" <<'EOF'
{
  "$schema": "https://clavarium.org/install/settings-v1.json",
  "version": 1,
  "name": "",
  "domain": "",
  "operators": [],
  "timezone": "Europe/Paris",
  "channel": "latest",
  "relay": "",
  "relay_user": "",
  "ssh_key": "",
  "locale": "en_US.UTF-8",
  "keyboard": "us"
}
EOF
fi
size=$(stat -c %s "$WORK/settings.json")
[ "$size" -le "$SETTINGS_SIZE" ] || { echo "settings: more than $SETTINGS_SIZE bytes" >&2; exit 1; }
printf '%*s' $((SETTINGS_SIZE - size)) '' >> "$WORK/settings.json"
cp settings-v1.schema.json cidata/clavarium/settings.py "$WORK/cidata/"
python3 -I "$WORK/cidata/settings.py" check "$WORK/settings.json" || { echo "settings: do not pass their own check" >&2; exit 1; }

# 5. The two FAT partitions. CLAVARIUM: FAT12, 2 MiB, the settings file written first,
#    so it sits on the first data cluster. CIDATA: the fixed autoinstall.
export MTOOLS_SKIP_CHECK=1
rm -f "$WORK/clavarium.fat" "$WORK/cidata.fat"
mkfs.vfat -F 12 -n CLAVARIUM -i 0C1A7A01 -C "$WORK/clavarium.fat" $((2 * 1024)) >/dev/null
mmd -i "$WORK/clavarium.fat" ::/clavarium
mcopy -i "$WORK/clavarium.fat" "$WORK/settings.json" ::/clavarium/settings.json
mkfs.vfat -n CIDATA -i 0C1A7A02 -C "$WORK/cidata.fat" $((4 * 1024)) >/dev/null
mcopy -i "$WORK/cidata.fat" cidata/user-data cidata/meta-data ::/
mmd -i "$WORK/cidata.fat" ::/clavarium
mcopy -s -i "$WORK/cidata.fat" cidata/clavarium/* "$WORK/cidata/settings-v1.schema.json" ::/clavarium/

# 6. The image: the ISO rebuilt with its own boot setup, the two partitions appended.
rm -f "$OUT"
xorriso -indev "$CACHE/$MINI" -outdev "$OUT" -boot_image any replay \
    -map "$WORK/initrd" /casper/initrd -map "$WORK/grub.cfg" /boot/grub/grub.cfg \
    -map "$WORK/md5sum.txt" /md5sum.txt \
    -append_partition 3 "$BASIC_DATA" "$WORK/clavarium.fat" \
    -append_partition 4 "$BASIC_DATA" "$WORK/cidata.fat" \
    -padding 0 >"$WORK/xorriso.log" 2>&1 || { tail "$WORK/xorriso.log" >&2; exit 1; }

# 7. Where the settings are: start of partition 3 + their place in its FAT.
start=$(sgdisk -i 3 "$OUT" | sed -n 's/^First sector: \([0-9]*\).*/\1/p')
infat=$(python3 -I -c 'import sys; print(open(sys.argv[1], "rb").read().find(open(sys.argv[2], "rb").read()))' "$WORK/clavarium.fat" "$WORK/settings.json")
[ "$infat" -ge 0 ]
offset=$(( start * 512 + infat ))
cmp -s <(dd if="$OUT" bs=1 skip="$offset" count="$SETTINGS_SIZE" status=none) "$WORK/settings.json" \
    || { echo "settings not found at $offset" >&2; exit 1; }
echo "$offset" > "$OUT.settings-offset"
echo "image:    $OUT ($(stat -c %s "$OUT") bytes)"
echo "settings: offset $offset, $SETTINGS_SIZE bytes (also in $OUT.settings-offset)"
# 8. The compressed copy, to download.
gzip -9 -n -c "$OUT" > "$OUT.gz"
( cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")" "$(basename "$OUT").gz" ) > "$OUT.sha256"
echo "gz:       $OUT.gz ($(stat -c %s "$OUT.gz") bytes)"
cat "$OUT.sha256"
