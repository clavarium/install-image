#!/bin/bash
# Clavarium install image, early command of the installer (live system, root).
# Settings -> /autoinstall.yaml. Fails (and so stops the installer, nothing
# erased yet) when the settings or the disk do not check out.
set -euo pipefail
HERE=/run/clavarium-cidata/clavarium
RUN=/run/clavarium
mkdir -p "$RUN" /run/clavarium-settings

# Messages on the console: English here; i18n/<lang>.sh replaces them once the
# settings are read (see settings.sh). A %s is filled in by printf.
A_STOP='STOPPED: %s'
A_NOTHING='Nothing was erased.'
A_E_PARTITION='CLAVARIUM partition not found'
A_E_SETTINGS='settings: %s'
A_E_TZ='unknown time zone: %s'
A_E_CONFIRMED='no disk was confirmed'
A_E_ONE_DISK='exactly one internal disk is needed (found: %s)'
A_NONE='none'
A_E_NOT_CONFIRMED='disk %s is not the one confirmed'
A_DISK='disk: /dev/%s; mode: %s'
A_WRITTEN='settings written, installing Ubuntu (about 15 min)'

log() { fmt=$1; shift; printf "clavarium: $fmt\n" "$@" | tee /dev/console >&2 || true; }
fail() { log "$A_STOP" "$(printf "$@")"; log "$A_NOTHING"; exit 1; }

mountpoint -q /run/clavarium-settings || mount -o ro LABEL=CLAVARIUM /run/clavarium-settings \
    || fail "$A_E_PARTITION"
cp /run/clavarium-settings/clavarium/settings.json "$RUN/settings.json"
cp "$HERE/settings.sh" "$HERE/settings.py" "$HERE/settings-v1.schema.json" "$HERE/firstboot.sh" "$HERE/clavarium-firstboot.service" "$RUN/"
rm -rf "$RUN/i18n"; cp -r "$HERE/i18n" "$RUN/i18n"
. "$RUN/settings.sh"
clav_load "$RUN/settings.json" || fail "$A_E_SETTINGS" "$CLAV_ERROR"
clav_i18n "$RUN/i18n"
[ -e "/usr/share/zoneinfo/$CLAV_TZ" ] || fail "$A_E_TZ" "$CLAV_TZ"

# The disk confirmed before the download (by its size), checked again: exactly
# one internal disk (not removable, not USB, not the stick), of that size.
want=""
for x in $(cat /proc/cmdline); do case $x in clavarium.sectors=*) want=${x#*=} ;; esac; done
[ -n "$want" ] || fail "$A_E_CONFIRMED"
stick=$(lsblk -no PKNAME "$(blkid -L CLAVARIUM)")
disks=()
while read -r name rm tran type; do
    [ "$type" = disk ] && [ "$rm" = 0 ] && [ "$tran" != usb ] && [ "$name" != "$stick" ] || continue
    case $name in loop*|sr*|pmem*|zram*|mmcblk*boot*) continue ;; esac
    [ "$(cat /sys/block/$name/device/type 2>/dev/null)" = SD ] && continue
    disks+=("$name")
done < <(lsblk -dn -o NAME,RM,TRAN,TYPE | awk '{ if (NF == 3) print $1, $2, "-", $3; else print }')
[ "${#disks[@]}" -eq 1 ] || fail "$A_E_ONE_DISK" "${disks[*]:-$A_NONE}"
disk=${disks[0]}
[ "$(cat /sys/block/$disk/size)" = "$want" ] || fail "$A_E_NOT_CONFIRMED" "$disk"
log "$A_DISK" "$disk" "$CLAV_MODE"

q() { printf "'%s'" "${1//\'/\'\'}"; }   # YAML single-quoted
pass=$(openssl passwd -6 "$(head -c 32 /dev/urandom | base64)")

{
cat <<YAML
autoinstall:
  version: 1
  locale: $(q "$CLAV_LOCALE")
  keyboard:
    layout: $(q "$CLAV_KEYBOARD")
  timezone: $(q "$CLAV_TZ")
  source:
    id: ubuntu-server-minimal
  network:
    version: 2
    ethernets:
      cable:
        match: {name: "e*"}
        dhcp4: true
        optional: true
      phone:
        match: {name: "usb*"}
        dhcp4: true
        optional: true
  storage:
    layout:
      name: direct
      match:
        path: /dev/$disk
  identity:
    hostname: $(q "$CLAV_HOST")
    username: operateur
    realname: Clavarium
    password: $(q "$pass")
YAML
if [ -n "$CLAV_SSH_KEY" ]; then
cat <<YAML
  ssh:
    install-server: true
    allow-pw: false
    authorized-keys:
      - $(q "$CLAV_SSH_KEY")
YAML
fi
cat <<YAML
  packages: [curl, ca-certificates]
  shutdown: reboot
  late-commands:
    - mkdir -p /target/etc/clavarium-install /target/etc/systemd/system/multi-user.target.wants
    - cp $RUN/settings.json $RUN/settings.sh $RUN/settings.py $RUN/settings-v1.schema.json /target/etc/clavarium-install/
    - cp -r $RUN/i18n /target/etc/clavarium-install/
    - install -m 0755 $RUN/firstboot.sh /target/usr/local/sbin/clavarium-firstboot
    - install -m 0644 $RUN/clavarium-firstboot.service /target/etc/systemd/system/clavarium-firstboot.service
    - ln -sf /etc/systemd/system/clavarium-firstboot.service /target/etc/systemd/system/multi-user.target.wants/clavarium-firstboot.service
YAML
# With a key, the operator logs in by SSH only (no password exists): sudo without
# one, as on Ubuntu's cloud images.
if [ -n "$CLAV_SSH_KEY" ]; then
cat <<YAML
    - sh -c 'echo "operateur ALL=(ALL) NOPASSWD:ALL" > /target/etc/sudoers.d/90-clavarium-operateur && chmod 0440 /target/etc/sudoers.d/90-clavarium-operateur'
YAML
fi
} > /autoinstall.yaml.new
mv /autoinstall.yaml.new /autoinstall.yaml
log "$A_WRITTEN"
