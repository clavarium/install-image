"""Offline checks of the settings reader and the translations.

    python3 tools/test-settings.py

- settings.py accepts the English keys and refuses an unknown (old) key;
- the defaults: en_US.UTF-8, us, language en;
- the default settings in build.sh pass the check and fit in 4096 bytes;
- each i18n/<lang>.sh is plain sh, and sets only strings the scripts define.
"""
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CID = os.path.join(ROOT, 'cidata', 'clavarium')
failed = 0


def ok(cond, what):
    global failed
    print(('ok   ' if cond else 'FAIL ') + what)
    failed += 0 if cond else 1


def run(settings, *args):
    with tempfile.TemporaryDirectory() as d:
        for f in ('settings.py',):
            with open(os.path.join(CID, f), 'rb') as a, open(os.path.join(d, f), 'wb') as b:
                b.write(a.read())
        with open(os.path.join(ROOT, 'settings-v1.schema.json'), 'rb') as a, \
                open(os.path.join(d, 'settings-v1.schema.json'), 'wb') as b:
            b.write(a.read())
        path = os.path.join(d, 'settings.json')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(settings if isinstance(settings, str) else json.dumps(settings))
        r = subprocess.run([sys.executable, '-I', os.path.join(d, 'settings.py'), *args[:1], path, *args[1:]],
                           capture_output=True, text=True)
        return r.returncode, r.stdout.strip(), r.stderr.strip()


good = {
    '$schema': 'https://clavarium.org/install/settings-v1.json', 'version': 1,
    'name': 'Home lab', 'domain': 'home.example.org', 'operators': ['a@example.org', 'b@example.org'],
    'timezone': 'Europe/Paris', 'channel': 'beta', 'relay': 'relay.example.net', 'relay_user': 'ubuntu',
    'ssh_key': 'ssh-ed25519 ' + 'A' * 68 + ' you@laptop', 'locale': 'fr_FR.UTF-8', 'keyboard': 'fr',
}
code, _, err = run(good, 'check')
ok(code == 0, f'new keys accepted {err}')
for key, want in [('host', 'home-lab'), ('mode', 'relay'), ('lang', 'fr'), ('operators', 'a@example.org,b@example.org'),
                  ('relay_user', 'ubuntu'), ('channel', 'beta')]:
    ok(run(good, 'get', key)[1] == want, f'get {key} = {want}')

for old in ('nom', 'domaine', 'operateurs', 'fuseau', 'canal', 'relais', 'compte_relais', 'cle_ssh', 'langue', 'clavier'):
    code, _, err = run({'version': 1, old: ''}, 'check')
    ok(code == 1 and f'"{old}": unknown' in err, f'old key {old} refused')

ok(run({'version': 1, 'relay': 'relay.example.net'}, 'check')[2] == 'key "domain": a relay needs a domain',
   'a relay needs a domain')
ok(run({'version': 1, 'domain': 'home.example.org'}, 'check')[2].startswith('key "operators"'),
   'a domain needs operators')
ok('line 1, column' in run('{"version": 1,', 'check')[2], 'invalid JSON: line and column')

# The administrator's password, chosen on the install page: a bcrypt hash only, and only with a domain.
HASH = '$2b$12$' + 'a' * 53
ok(run({**good, 'password_hash': HASH}, 'get', 'password_hash')[1] == HASH, 'a chosen password: its hash read back')
ok(run(good, 'get', 'password_hash')[1] == '', 'no chosen password: empty')
for bad in ('secret', '$2b$04$' + 'a' * 53, HASH + 'a', '$1$' + 'a' * 57):
    ok(run({**good, 'password_hash': bad}, 'check')[0] == 1, f'not a bcrypt hash refused: {bad[:12]}')
ok(run({'version': 1, 'password_hash': HASH}, 'check')[2].startswith('key "domain": a chosen password'),
   'a chosen password needs a domain')

minimal = {'version': 1}
for key, want in [('locale', 'en_US.UTF-8'), ('keyboard', 'us'), ('lang', 'en'), ('mode', 'local'), ('host', 'clavarium')]:
    ok(run(minimal, 'get', key)[1] == want, f'default {key} = {want}')

with open(os.path.join(ROOT, 'build.sh'), encoding='utf-8') as f:
    build = f.read()
default = re.search(r"cat > \"\$WORK/settings.json\" <<'EOF'\n(.*?)\nEOF\n", build, re.S).group(1) + '\n'
ok(len(default.encode()) <= 4096, 'build.sh default settings fit in 4096 bytes')
padded = default + ' ' * (4096 - len(default.encode()))
ok(run(padded, 'check')[0] == 0, 'build.sh default settings, padded, pass the check')
ok(padded.startswith('{\n  "$schema": "https://clavarium.org/install/settings-v1.json"'),
   'build.sh default settings start where pieces.sh looks (offset = "$schema" - 4)')

# Translations: plain sh, and only names the scripts define (B_ initrd, A_ autoinstall, F_ first boot).
scripts = {'B_': os.path.join(ROOT, 'initrd', '30mini-iso-menu'),
           'A_': os.path.join(CID, 'gen-autoinstall.sh'),
           'F_': os.path.join(CID, 'firstboot.sh')}
ASSIGN = r"""\b(%s[A-Z0-9_]+)=('([^']*)'|"([^"]*)")"""
english = {}
for prefix, path in scripts.items():
    with open(path, encoding='utf-8') as f:
        for m in re.finditer(ASSIGN % prefix, f.read()):
            english[m.group(1)] = m.group(3) if m.group(3) is not None else m.group(4)
defined = set(english)
i18n = os.path.join(CID, 'i18n')
for name in sorted(os.listdir(i18n)):
    path = os.path.join(i18n, name)
    ok(re.fullmatch(r'[a-z]{2,3}\.sh', name) is not None, f'{name}: named <lang>.sh')
    ok(subprocess.run(['sh', '-n', path]).returncode == 0, f'{name}: sh -n')
    with open(path, encoding='utf-8') as f:
        lines = [l for l in f.read().split('\n') if l.strip() and not l.startswith('#')]
    names = set()
    for l in lines:
        names |= set(re.findall(r"(?:^|; )([A-Z][A-Z0-9_]*)=", l))
    plain = all(re.fullmatch(r"""([A-Z][A-Z0-9_]*=('[^']*'|"[^"$`\\]*")(; )?)+""", l) for l in lines)
    ok(plain, f'{name}: plain assignments only')
    ok(names <= defined, f'{name}: sets only defined strings {sorted(names - defined)}')
    ok(defined <= names, f'{name}: translates every string {sorted(defined - names)}')
    with open(path, encoding='utf-8') as f:
        trans = {m.group(1): m.group(3) if m.group(3) is not None else m.group(4)
                 for m in re.finditer(ASSIGN % '[BAF]_', f.read())}
    odd = [k for k in trans if k in english and trans[k].count('%s') != english[k].count('%s')]
    ok(not odd, f'{name}: same %s count as English {odd}')
    out = subprocess.run(['sh', '-c', '. "$1" && printf "$B_ERASE" x y z', 'sh', path], capture_output=True, text=True)
    ok(out.returncode == 0 and 'x y (z)' in out.stdout, f'{name}: sources in sh')

print('fail', failed)
sys.exit(1 if failed else 0)
