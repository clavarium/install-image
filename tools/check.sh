#!/bin/sh
# The whole suite, offline (no build, no VM): run by hooks/pre-push, and by hand.
#   sh tools/check.sh
# Ends with "fail 0" when all is green.
cd "$(dirname "$0")/.." || exit 1
fail=0
step() { echo "--- $1"; shift; "$@" || { fail=$((fail + 1)); echo "FAILED: $*"; }; }

for f in build.sh pieces.sh initrd/30mini-iso-menu cidata/clavarium/*.sh cidata/clavarium/i18n/*.sh hooks/* tools/*.sh; do
    case $(head -n 1 "$f") in '#!/bin/bash') sh=bash ;; *) sh=sh ;; esac
    case $f in cidata/clavarium/settings.sh) sh=bash ;; esac   # sourced by the bash scripts
    $sh -n "$f" || { fail=$((fail + 1)); echo "FAILED: $sh -n $f"; }
done
echo "--- shell syntax: done"
step "python syntax" python3 -m py_compile cidata/clavarium/settings.py tools/check-ai-names.py \
    tools/check-language.py tools/check-shapes.py tools/test-settings.py
step "JSON" python3 -c 'import json, sys; json.load(open(sys.argv[1]))' settings-v1.schema.json
step "English only" python3 tools/check-language.py tree
step "no assistant signature" python3 tools/check-ai-names.py tracked
step "shapes" python3 tools/check-shapes.py
step "settings and translations" python3 tools/test-settings.py
find . -name __pycache__ -prune -exec rm -rf {} +
echo "fail $fail"
[ "$fail" = 0 ]
