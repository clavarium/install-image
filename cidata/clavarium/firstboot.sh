#!/bin/bash
# Clavarium install image: first boot of the installed Ubuntu. Installs Clavarium
# with the settings copied from the stick (/etc/clavarium-install/settings.json),
# on the console. Runs again at the next boot until it has succeeded.
set -uo pipefail
ETC=/etc/clavarium-install
LOG=/var/log/clavarium-firstboot.log
. "$ETC/settings.sh"

# Messages: English here; $ETC/i18n/<lang>.sh replaces them (see settings.sh).
# A %s is filled in by printf.
F_TITLE='Clavarium: install'
F_DURATION='About 30 min more (45 min in all). Do not unplug.'
F_FAILED='FAILED: %s'
F_DETAILS='Details: %s. Restart to try again.'
F_SETTINGS='settings: %s'
F_NETWORK='Waiting for the network ...'
F_ALREADY='Clavarium is already online (%s).'
F_E_DOWNLOAD='downloading the installer'
F_E_INSTALL='installing Clavarium'
F_INSTALLED='Clavarium installed in %s min.'
F_LOCAL='%s (on this machine only: trial mode)'
F_E_ONLINE='going online'
F_CODE='Now type the invitation code (8 characters).'
F_CODE_ENTER='(Enter with no code: this machine sets up the relay %s itself): '
F_RELAY_FAILED='The relay setup did not work. Try again.'
F_CODE_FAILED='This code did not work. Try again (or ask for a new one).'
F_READY='Clavarium is ready'
F_ADDRESS='Address: %s'
F_OTHERS='Other operators, to add in Settings: %s'

say() { fmt=$1; shift; printf "  $fmt\n" "$@"; }
banner() { echo; echo "  ===== $* ====="; echo; }
again() { echo; say "$F_FAILED" "$*"; say "$F_DETAILS" "$LOG"; exit 1; }

main() {

clav_load "$ETC/settings.json" || { banner "$F_TITLE"; again "$(printf "$F_SETTINGS" "$CLAV_ERROR")"; }
clav_i18n "$ETC/i18n"
banner "$F_TITLE"
say "$F_DURATION"

say "$F_NETWORK"
for i in $(seq 1 60); do curl -fsS -o /dev/null --max-time 5 https://clavarium.org/ && break; sleep 5; done

# apt at first boot (cloud-init, daily updates) may hold the lock: wait for it
# instead of failing (found in the VM test: "Could not get lock").
echo 'DPkg::Lock::Timeout "1200";' > /etc/apt/apt.conf.d/90clavarium-lock-wait

# Online already (server mode for this domain): done, even if `clavarium online` failed
# after the switch (seen in the relay test: a crash while waiting for the certificate).
online() { grep -q -- "--public-origin https://$CLAV_DOMAIN\b" /etc/systemd/system/clavarium.service 2>/dev/null; }
if [ -n "$CLAV_DOMAIN" ] && online; then
    say "$F_ALREADY" "https://$CLAV_DOMAIN"
else
    args=(--channel "$CLAV_CHANNEL")
    [ -z "$CLAV_NAME" ] || args+=(--name "$CLAV_NAME")
    start=$(date +%s)
    curl -fsSL https://clavarium.org/install.sh -o /run/clavarium-install.sh || again "$F_E_DOWNLOAD"
    bash /run/clavarium-install.sh "${args[@]}" < /dev/null || again "$F_E_INSTALL"
    say "$F_INSTALLED" "$(( ($(date +%s) - start) / 60 ))"
fi
admin=${CLAV_OPERATORS%%,*}
# The administrator's password, chosen on the install page: only its hash is here.
pw=()
[ -z "$CLAV_PASSWORD_HASH" ] || pw=(--password-hash "$CLAV_PASSWORD_HASH")
case $CLAV_MODE in
    local)
        address=$(printf "$F_LOCAL" "http://127.0.0.1:7717") ;;
    direct)
        online || /usr/local/bin/clavarium online --port --domain "$CLAV_DOMAIN" --admin "$admin" "${pw[@]}" || online || again "$F_E_ONLINE"
        address="https://$CLAV_DOMAIN" ;;
    relay)
        # A code: this machine joins the relay of the principal named in "relay".
        # No code (Enter): this machine sets the relay up itself ("relay" is the
        # relay machine) and becomes its principal.
        while ! online; do
            echo
            say "$F_CODE"
            read -r -p "  $(printf "$F_CODE_ENTER" "$CLAV_RELAY")" code
            code=$(printf '%s' "$code" | tr -d ' ')
            if [ -z "$code" ]; then
                ruser=()
                [ -z "$CLAV_RELAY_USER" ] || ruser=(--relay-user "$CLAV_RELAY_USER")
                /usr/local/bin/clavarium online --relay "$CLAV_RELAY" "${ruser[@]}" --domain "$CLAV_DOMAIN" --admin "$admin" "${pw[@]}" || online && break
                say "$F_RELAY_FAILED"
            else
                /usr/local/bin/clavarium online --relay "$CLAV_RELAY" --domain "$CLAV_DOMAIN" --admin "$admin" "${pw[@]}" --join "$code" || online && break
                say "$F_CODE_FAILED"
            fi
        done
        address="https://$CLAV_DOMAIN" ;;
esac
others=${CLAV_OPERATORS#"$admin"}; others=${others#,}

mkdir -p /var/lib/clavarium-install
touch /var/lib/clavarium-install/done
banner "$F_READY"
say "$F_ADDRESS" "$address"
[ -z "$others" ] || say "$F_OTHERS" "$others"
echo
}

# Through a pipe, not exec > >(tee): systemd ends what is left of the service when
# the script returns, and a tee behind a process substitution lost the last lines.
main 2>&1 | tee -a "$LOG"
exit "${PIPESTATUS[0]}"
