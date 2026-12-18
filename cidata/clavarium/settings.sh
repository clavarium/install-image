# Clavarium install image: the settings (clavarium/settings.json, version 1) for the
# shell scripts. Reading and checking are done by settings.py (python3, json, the
# schema settings-v1.schema.json beside it): the settings file itself is never
# sourced nor evaluated. Source this file, then: clav_load FILE.
# On success: CLAV_NAME CLAV_HOST CLAV_DOMAIN CLAV_OPERATORS (comma-separated)
# CLAV_TZ CLAV_CHANNEL CLAV_RELAY CLAV_RELAY_USER CLAV_SSH_KEY CLAV_LOCALE
# CLAV_KEYBOARD CLAV_LANG (fr for fr_FR.UTF-8) CLAV_MODE (local | direct | relay)
# CLAV_PASSWORD_HASH (the administrator's chosen password, as a bcrypt hash; or empty).
# On failure: returns 1, CLAV_ERROR says why (the key, or the line and column).
#
# Messages: clav_i18n DIR sources DIR/<CLAV_LANG>.sh when it exists. Its plain
# assignments replace the English strings (B_*, A_*, F_*) the script set before.
CLAV_PY="$(dirname "${BASH_SOURCE[0]:-$0}")/settings.py"

clav_load() {
    CLAV_ERROR=$(python3 -I "$CLAV_PY" check "$1" 2>&1) || return 1
    _g() { python3 -I "$CLAV_PY" get "$1" "$2"; }
    CLAV_NAME=$(_g "$1" name); CLAV_HOST=$(_g "$1" host); CLAV_DOMAIN=$(_g "$1" domain)
    CLAV_OPERATORS=$(_g "$1" operators); CLAV_TZ=$(_g "$1" timezone); CLAV_CHANNEL=$(_g "$1" channel)
    CLAV_RELAY=$(_g "$1" relay); CLAV_RELAY_USER=$(_g "$1" relay_user); CLAV_SSH_KEY=$(_g "$1" ssh_key)
    CLAV_LOCALE=$(_g "$1" locale); CLAV_KEYBOARD=$(_g "$1" keyboard); CLAV_MODE=$(_g "$1" mode)
    CLAV_LANG=$(_g "$1" lang); CLAV_PASSWORD_HASH=$(_g "$1" password_hash)
}

clav_i18n() {
    case ${CLAV_LANG:-en} in *[!a-z]*) return 0 ;; esac   # a file name, nothing else
    [ ! -r "$1/$CLAV_LANG.sh" ] || . "$1/$CLAV_LANG.sh"
}
