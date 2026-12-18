"""What can be checked without naming anybody (ported from the binder repository).

    python3 tools/check-shapes.py

The leak guard (hooks/guard.sh) knows NAMES and lives outside the repository.
This half knows SHAPES and runs anywhere: a home directory, an e-mail address,
a machine's address. Every rule is an allowlist of shapes, never a list of names.
"""
import re
import subprocess
import sys

RULES = [
    ('a home directory', re.compile(r'/(home|Users)/[A-Za-z0-9._-]+/'), lambda m: False),
    ('an e-mail address', re.compile(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
     lambda m: re.search(r'@(example\.(com|org|net)|users\.noreply\.github\.com|openssh\.com)$|\.service$', m, re.I)),
    ('a machine address', re.compile(r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b'),
     lambda m: m in ('127.0.0.1', '0.0.0.0', '255.255.255.255')),
]


def main():
    files = subprocess.run(['git', 'ls-files', '--cached', '--others', '--exclude-standard'],
                           capture_output=True, text=True, check=True).stdout.split('\n')
    bad = []
    for path in filter(None, files):
        try:
            with open(path, encoding='utf-8') as f:
                text = f.read()
        except (OSError, UnicodeDecodeError):
            continue
        for name, find, allow in RULES:
            for m in find.finditer(text):
                if not allow(m.group(0)):
                    bad.append(f'{path}:{text.count(chr(10), 0, m.start()) + 1}: {name}')
    if bad:
        print('REFUSED: something with the shape of a person or a machine.\n', file=sys.stderr)
        for line in bad[:30]:
            print('  ' + line, file=sys.stderr)
        return 1
    print('shapes: no home path, e-mail or machine address')
    return 0


if __name__ == '__main__':
    sys.exit(main())
