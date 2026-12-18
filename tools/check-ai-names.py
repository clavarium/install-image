"""No assistant signs anything here.

Ported from the binder repository's tools/check-ai-names.mjs (this repository has
no npm). The tools that write code leave their name behind by default: a
co-author trailer, a session URL, an author field. This refuses the next one.

    python3 tools/check-ai-names.py message FILE   the commit message   (hooks/commit-msg)
    python3 tools/check-ai-names.py staged         git identity + added lines (hooks/pre-commit)
    python3 tools/check-ai-names.py range RANGE    commits being pushed (hooks/pre-push)
    python3 tools/check-ai-names.py tracked        every tracked file   (tools/check.sh)

In a message, the identity and pushed commits, a NAME is refused. In file
content, only the SHAPE of a signature (a co-author trailer, a session id).

The list has to name the names, so this file exempts itself by path, and only
itself.
"""
import re
import subprocess
import sys

SELF = 'tools/check-ai-names.py'

NAMES = [
    # the vendors
    'claude', 'anthropic', 'openai', 'chatgpt', 'copilot', 'gemini',
    'codex', 'codeium', 'llama', 'bard', 'grok', 'deepseek', 'qwen',
    'kimi', 'windsurf', 'aider', 'tabnine',
    # the models
    'opus', 'sonnet', 'haiku', 'fable', 'mistral',
    # the generations
    r'gpt-?[0-9]+(\.[0-9]+)?[a-z]?',
]
NEEDLE = re.compile(r'\b(' + '|'.join(NAMES) + r')\b', re.I)

SHAPES = [
    (re.compile(r'session_[A-Za-z0-9_-]{16,}'), 'a session identifier'),
    (re.compile(r'^\s*Co-Authored-By:.*<[^@>]+@(?!example\.(com|org|net)|users\.noreply\.github\.com)[^>]+>', re.I),
     'a co-author trailer'),
]


def findings(text, where, names=True):
    out = []
    for line in text.split('\n'):
        for pattern, what in SHAPES:
            if pattern.search(line):
                out.append(f'{where}: {what} -- {line.strip()[:90]}')
        if names:
            # Also read with markup removed: a name cut by a tag is still a name.
            for body in (line, re.sub(r'</?[a-zA-Z][^>]*>', '', line)):
                hit = NEEDLE.search(body)
                if hit:
                    out.append(f'{where}: {hit.group(0)} -- {line.strip()[:90]}')
                    break
    return out


def git(*args):
    return subprocess.run(['git', *args], capture_output=True, text=True, errors='replace', check=True).stdout


def main(argv):
    mode = argv[1] if len(argv) > 1 else 'tracked'
    bad = []
    if mode == 'message':
        with open(argv[2], encoding='utf-8', errors='replace') as f:
            text = '\n'.join(l for l in f.read().split('\n') if not l.startswith('#'))
        bad = findings(text, 'the commit message')
    elif mode == 'staged':
        who = ' '.join(subprocess.run(['git', 'config', k], capture_output=True, text=True).stdout.strip()
                       for k in ('user.name', 'user.email'))
        bad = findings(who, 'git identity')
        added, in_self = [], False
        for l in git('diff', '--cached', '--unified=0').split('\n'):
            if l.startswith('+++ '):
                in_self = re.sub(r'^b/', '', l[4:]) == SELF
            elif l.startswith('+') and not in_self:
                added.append(l[1:])
        bad += findings('\n'.join(added), 'a line this commit adds', names=False)
    elif mode == 'range':
        rng = argv[2] if len(argv) > 2 else 'HEAD'
        try:
            log = git('log', '--format=%an%n%ae%n%cn%n%ce%n%B', rng)
        except subprocess.CalledProcessError as e:
            # Fails closed: a range that cannot be read has not been checked.
            print(f'REFUSED: cannot read the range {rng}: {e.stderr.strip()}', file=sys.stderr)
            return 1
        bad = findings(log, 'a commit being pushed')
    elif mode == 'tracked':
        for path in git('ls-files').split('\n'):
            if not path or path == SELF:
                continue
            try:
                with open(path, encoding='utf-8') as f:
                    text = f.read()
            except (OSError, UnicodeDecodeError):
                continue
            bad += findings(text, path, names=False)
    else:
        print(__doc__, file=sys.stderr)
        return 64
    if bad:
        print('REFUSED: an assistant signs, or is named where nothing needs a name.\n', file=sys.stderr)
        for line in bad[:20]:
            print('  ' + line, file=sys.stderr)
        if len(bad) > 20:
            print(f'  ... and {len(bad) - 20} more', file=sys.stderr)
        return 1
    print({'message': 'commit message: no assistant named',
           'staged': 'staged changes and git identity: no assistant signature',
           'range': 'commits to push: no assistant named'}.get(mode, 'tracked files: no assistant signature'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
