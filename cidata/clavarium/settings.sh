# Clavarium install image: the settings (clavarium/settings.json, version 1) for the
# shell scripts. Reading and checking are done by settings.py (python3, json, the
# schema settings-v1.schema.json beside it): the settings file itself is never
# sourced nor evaluated. Source this file, then: clav_load FILE.
# On success: CLAV_NAME CLAV_HOST CLAV_DOMAIN CLAV_OPERATORS (comma-separated)
# CLAV_TZ CLAV_CHANNEL CLAV_RELAY CLAV_RELAY_USER CLAV_SSH_KEY CLAV_LOCALE
# CLAV_KEYBOARD CLAV_MODE (local | direct | relay). On failure: returns 1,
# CLAV_ERROR says why (French: the key, or the line and column).
CLAV_PY="$(dirname "${BASH_SOURCE[0]:-$0}")/settings.py"

clav_load() {
    CLAV_ERROR=$(python3 -I "$CLAV_PY" check "$1" 2>&1) || return 1
    _g() { python3 -I "$CLAV_PY" get "$1" "$2"; }
    CLAV_NAME=$(_g "$1" nom); CLAV_HOST=$(_g "$1" hote); CLAV_DOMAIN=$(_g "$1" domaine)
    CLAV_OPERATORS=$(_g "$1" operateurs); CLAV_TZ=$(_g "$1" fuseau); CLAV_CHANNEL=$(_g "$1" canal)
    CLAV_RELAY=$(_g "$1" relais); CLAV_RELAY_USER=$(_g "$1" compte_relais); CLAV_SSH_KEY=$(_g "$1" cle_ssh)
    CLAV_LOCALE=$(_g "$1" langue); CLAV_KEYBOARD=$(_g "$1" clavier); CLAV_MODE=$(_g "$1" mode)
}
