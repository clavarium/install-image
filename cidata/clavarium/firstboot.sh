#!/bin/bash
# Clavarium install image: first boot of the installed Ubuntu. Installs Clavarium
# with the settings copied from the stick (/etc/clavarium-install/settings.json),
# on the console. Runs again at the next boot until it has succeeded.
set -uo pipefail
ETC=/etc/clavarium-install
LOG=/var/log/clavarium-firstboot.log
. "$ETC/settings.sh"

banner() { echo; echo "  ===== $* ====="; echo; }
again() { echo; echo "  ÉCHEC : $*"; echo "  Détails : $LOG. Redémarrez pour réessayer."; exit 1; }

main() {

banner "Clavarium : installation"
echo "  Environ 30 min encore (45 min en tout), ne débranchez pas."
clav_load "$ETC/settings.json" || again "réglages : $CLAV_ERROR"

echo "  Attente du réseau ..."
for i in $(seq 1 60); do curl -fsS -o /dev/null --max-time 5 https://clavarium.org/ && break; sleep 5; done

# apt at first boot (cloud-init, daily updates) may hold the lock: wait for it
# instead of failing (found in the VM test: "Could not get lock").
echo 'DPkg::Lock::Timeout "1200";' > /etc/apt/apt.conf.d/90clavarium-lock-wait

# Online already (server mode for this domain): done, even if `clavarium online` failed
# after the switch (seen in the relay test: a crash while waiting for the certificate).
online() { grep -q -- "--public-origin https://$CLAV_DOMAIN\b" /etc/systemd/system/clavarium.service 2>/dev/null; }
if [ -n "$CLAV_DOMAIN" ] && online; then
    echo "  Clavarium est déjà en ligne (https://$CLAV_DOMAIN)."
else
    args=(--channel "$CLAV_CHANNEL")
    [ -z "$CLAV_NAME" ] || args+=(--name "$CLAV_NAME")
    start=$(date +%s)
    curl -fsSL https://clavarium.org/install.sh -o /run/clavarium-install.sh || again "téléchargement de l'installateur"
    bash /run/clavarium-install.sh "${args[@]}" < /dev/null || again "installation de Clavarium"
    echo "  Clavarium installé en $(( ($(date +%s) - start) / 60 )) min."
fi
admin=${CLAV_OPERATORS%%,*}
case $CLAV_MODE in
    local)
        address="http://127.0.0.1:7717 (sur cette machine seulement : mode essai)" ;;
    direct)
        online || /usr/local/bin/clavarium online --port --domain "$CLAV_DOMAIN" --admin "$admin" || online || again "mise en ligne"
        address="https://$CLAV_DOMAIN" ;;
    relay)
        # A code: this machine joins the relay of the principal named in "relay".
        # No code (Enter): this machine sets the relay up itself ("relay" is the
        # relay machine) and becomes its principal.
        while ! online; do
            echo
            echo "  Tapez maintenant le code d'invitation (8 caractères)."
            read -r -p "  (Entrée sans code : cette machine installe elle-même le relais $CLAV_RELAY) : " code
            code=$(printf '%s' "$code" | tr -d ' ')
            if [ -z "$code" ]; then
                ruser=()
                [ -z "$CLAV_RELAY_USER" ] || ruser=(--relay-user "$CLAV_RELAY_USER")
                /usr/local/bin/clavarium online --relay "$CLAV_RELAY" "${ruser[@]}" --domain "$CLAV_DOMAIN" --admin "$admin" || online && break
                echo "  La mise en place du relais n'a pas abouti. Réessayez."
            else
                /usr/local/bin/clavarium online --relay "$CLAV_RELAY" --domain "$CLAV_DOMAIN" --admin "$admin" --join "$code" || online && break
                echo "  Ce code n'a pas marché. Réessayez (ou demandez-en un nouveau)."
            fi
        done
        address="https://$CLAV_DOMAIN" ;;
esac
others=${CLAV_OPERATORS#"$admin"}; others=${others#,}

mkdir -p /var/lib/clavarium-install
touch /var/lib/clavarium-install/done
banner "Clavarium est prêt"
echo "  Adresse : $address"
[ -z "$others" ] || echo "  Autres opérateurs à ajouter dans Réglages : $others"
echo
}

# Through a pipe, not exec > >(tee): systemd ends what is left of the service when
# the script returns, and a tee behind a process substitution lost the last lines.
main 2>&1 | tee -a "$LOG"
exit "${PIPESTATUS[0]}"
