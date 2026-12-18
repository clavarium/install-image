"""Clavarium install settings, version 1: read and checked, never evaluated.

    python3 -I settings.py check FILE         exit 0, or the error (English) on stderr, exit 1
    python3 -I settings.py get FILE KEY       one value on stdout (lists: comma-separated)

The checks follow settings-v1.schema.json, read from beside this file: type, const,
enum, pattern, items, uniqueItems, maxItems, required, additionalProperties, and
the schema's three conditions (a domain needs operators; a relay, or a chosen
password, needs a domain).
Derived keys for `get`: mode (local | direct | relay), host (machine name), lang
(the language of `locale`: fr for fr_FR.UTF-8, picks the stick's messages).
Errors stay in English: a file that fails its check cannot be trusted for its language.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = os.path.join(HERE, 'settings-v1.schema.json')


class Bad(Exception):
    pass


def load(path):
    try:
        with open(path, 'rb') as f:
            raw = f.read()
    except OSError:
        raise Bad(f'settings file not found ({path})')
    try:
        text = raw.decode('utf-8').lstrip('﻿')
    except UnicodeDecodeError as e:
        raise Bad(f'settings file: byte {e.start} is not UTF-8')
    try:
        data = json.loads(text)  # trailing spaces (the padding) are allowed by JSON
    except json.JSONDecodeError as e:
        raise Bad(f'settings file, line {e.lineno}, column {e.colno}: invalid JSON ({e.msg})')
    with open(SCHEMA, encoding='utf-8') as f:
        schema = json.load(f)
    check(data, schema)
    return normal(data, schema)


def check_value(key, value, rule):
    if 'const' in rule and value != rule['const']:
        raise Bad(f'key "{key}": must be {json.dumps(rule["const"])}')
    if 'enum' in rule and value not in rule['enum']:
        raise Bad(f'key "{key}": one of {", ".join(rule["enum"])}')
    kind = rule.get('type')
    if kind == 'string' and not isinstance(value, str):
        raise Bad(f'key "{key}": text in quotes expected')
    if kind == 'array':
        if not isinstance(value, list):
            raise Bad(f'key "{key}": a list [..] expected')
        if 'maxItems' in rule and len(value) > rule['maxItems']:
            raise Bad(f'key "{key}": {rule["maxItems"]} at most')
        if rule.get('uniqueItems') and len(set(map(json.dumps, value))) != len(value):
            raise Bad(f'key "{key}": a value is repeated')
        for i, item in enumerate(value):
            check_value(f'{key}[{i}]', item, rule.get('items', {}))
    if 'pattern' in rule and isinstance(value, str) and not re.fullmatch(rule['pattern'], value):
        raise Bad(f'key "{key}": invalid value ({value[:80]!r})')


def check(data, schema):
    if not isinstance(data, dict):
        raise Bad('settings file: an object {..} expected')
    props = schema['properties']
    for key in schema.get('required', []):
        if key not in data:
            raise Bad(f'key "{key}": missing')
    for key, value in data.items():
        if key not in props:
            raise Bad(f'key "{key}": unknown (version 1)')
        check_value(key, value, props[key])
    # The schema's allOf, by hand.
    if data.get('domain') and not data.get('operators'):
        raise Bad('key "operators": at least one address with a domain')
    if data.get('relay') and not data.get('domain'):
        raise Bad('key "domain": a relay needs a domain')
    if data.get('password_hash') and not data.get('domain'):
        raise Bad('key "domain": a chosen password needs a domain (trial mode has no sign-in)')


def normal(data, schema):
    props = schema['properties']
    v = {k: data.get(k, props[k].get('default', '')) for k in props if k not in ('$schema', 'version')}
    v['operators'] = list(v['operators'] or [])
    v['mode'] = 'local' if not v['domain'] else ('relay' if v['relay'] else 'direct')
    host = re.sub(r'[^a-z0-9-]', '', re.sub(r'[ ._]', '-', v['name'].lower())).strip('-')[:63]
    v['host'] = host or 'clavarium'
    v['lang'] = v['locale'].split('_')[0]
    return v


def main(argv):
    if len(argv) < 3 or argv[1] not in ('check', 'get') or (argv[1] == 'get' and len(argv) != 4):
        print(__doc__, file=sys.stderr)
        return 64
    try:
        v = load(argv[2])
    except Bad as e:
        print(e, file=sys.stderr)
        return 1
    if argv[1] == 'get':
        if argv[3] not in v:
            print(f'unknown key: {argv[3]}', file=sys.stderr)
            return 64
        x = v[argv[3]]
        print(','.join(x) if isinstance(x, list) else x)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
