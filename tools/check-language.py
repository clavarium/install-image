"""Everything in English; other languages only in i18n/ translation files.

    python3 tools/check-language.py tree           every file git knows or would add
    python3 tools/check-language.py staged         the lines a commit adds (hooks/pre-commit)
    python3 tools/check-language.py message FILE   the commit message (hooks/commit-msg)

Refuses French: its accented letters, its quotation marks, and common French
words. Files under an i18n/ directory are exempt, and so is this file, which
has to name what it refuses.
"""
import re
import subprocess
import sys

SELF = 'tools/check-language.py'

ACCENTS = re.compile('[àâçéèêëîïôûùüÿœæÀÂÇÉÈÊËÎÏÔÛÙÜŸŒÆ«»]')

# Common French words, matched as whole words, as written or capitalised. Words
# that are also English or code (de, la, du, en, et, plus, canal, ...) are left out,
# and so are oui and the old settings keys: English text may name them.
WORDS = [
    'les', 'des', 'une', 'est', 'avec', 'dans', 'pour', 'sur', 'pas', 'sont',
    'cette', 'ces', 'nous', 'vous', 'votre', 'aucun', 'aucune', 'rien', 'tout',
    'toute', 'mais', 'donc', 'puis', 'encore', 'leur', 'qui', 'que', 'quand',
    'avant', 'chaque', 'disque', 'fichier', 'introuvable', 'effacer', 'tapez',
    'redemarrez', 'debranchez', 'retirez', 'recommencez', 'reessayez',
    'reglages',
]
WORD = re.compile(r'(?<![\w-])(' + '|'.join(w for x in WORDS for w in (x, x.capitalize())) + r')(?![\w-])')


def exempt(path):
    return path == SELF or path.startswith('i18n/') or '/i18n/' in path


def findings(text, where):
    out = []
    for n, line in enumerate(text.split('\n'), 1):
        hit = ACCENTS.search(line) or WORD.search(line)
        if hit:
            out.append(f'{where}:{n}: "{hit.group(0)}" -- {line.strip()[:90]}')
    return out


def git(*args):
    return subprocess.run(['git', *args], capture_output=True, text=True, errors='replace', check=True).stdout


def main(argv):
    mode = argv[1] if len(argv) > 1 else 'tree'
    bad = []
    if mode == 'tree':
        for path in git('ls-files', '--cached', '--others', '--exclude-standard').split('\n'):
            if not path or exempt(path):
                continue
            try:
                with open(path, encoding='utf-8') as f:
                    bad += findings(f.read(), path)
            except (OSError, UnicodeDecodeError):
                continue
    elif mode == 'staged':
        path, added = '', []
        for l in git('diff', '--cached', '--unified=0').split('\n'):
            if l.startswith('+++ '):
                path = re.sub(r'^b/', '', l[4:])
                if not exempt(path):
                    added.append((path, path))    # the file's name counts too
            elif l.startswith('+') and not exempt(path):
                added.append((path, l[1:]))
        for path, line in added:
            bad += [f.replace(':1:', ':', 1) for f in findings(line, path)]
    elif mode == 'message':
        with open(argv[2], encoding='utf-8', errors='replace') as f:
            text = '\n'.join(l for l in f.read().split('\n') if not l.startswith('#'))
        bad = findings(text, 'the commit message')
    else:
        print(__doc__, file=sys.stderr)
        return 64
    if bad:
        print('REFUSED: French outside i18n/. Everything here is in English (CONTRIBUTING.md);', file=sys.stderr)
        print('a translation goes in an i18n/ file.\n', file=sys.stderr)
        for line in bad[:30]:
            print('  ' + line, file=sys.stderr)
        if len(bad) > 30:
            print(f'  ... and {len(bad) - 30} more', file=sys.stderr)
        return 1
    print({'staged': 'staged changes: English only',
           'message': 'commit message: English only'}.get(mode, 'tree: English only (i18n/ aside)'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
