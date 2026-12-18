"""Clavarium install settings, version 1: read and checked, never evaluated.

    python3 -I settings.py check FILE         exit 0, or the error (French) on stderr, exit 1
    python3 -I settings.py get FILE KEY       one value on stdout (lists: comma-separated)

The checks follow settings-v1.schema.json, read from beside this file: type, const,
enum, pattern, items, uniqueItems, maxItems, required, additionalProperties, and
the schema's two conditions (a domain needs operators; a relay needs a domain).
Derived keys for `get`: mode (local | direct | relay), hote (machine name).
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
        raise Bad(f'fichier de réglages introuvable ({path})')
    try:
        text = raw.decode('utf-8').lstrip('﻿')
    except UnicodeDecodeError as e:
        raise Bad(f'fichier de réglages : octet {e.start} n\'est pas de l\'UTF-8')
    try:
        data = json.loads(text)  # trailing spaces (the padding) are allowed by JSON
    except json.JSONDecodeError as e:
        raise Bad(f'fichier de réglages, ligne {e.lineno}, colonne {e.colno} : JSON invalide ({e.msg})')
    with open(SCHEMA, encoding='utf-8') as f:
        schema = json.load(f)
    check(data, schema)
    return normal(data, schema)


def check_value(key, value, rule):
    if 'const' in rule and value != rule['const']:
        raise Bad(f'clé « {key} » : doit valoir {json.dumps(rule["const"])}')
    if 'enum' in rule and value not in rule['enum']:
        raise Bad(f'clé « {key} » : une de {", ".join(rule["enum"])}')
    kind = rule.get('type')
    if kind == 'string' and not isinstance(value, str):
        raise Bad(f'clé « {key} » : du texte entre guillemets est attendu')
    if kind == 'array':
        if not isinstance(value, list):
            raise Bad(f'clé « {key} » : une liste [..] est attendue')
        if 'maxItems' in rule and len(value) > rule['maxItems']:
            raise Bad(f'clé « {key} » : {rule["maxItems"]} au plus')
        if rule.get('uniqueItems') and len(set(map(json.dumps, value))) != len(value):
            raise Bad(f'clé « {key} » : une valeur est en double')
        for i, item in enumerate(value):
            check_value(f'{key}[{i}]', item, rule.get('items', {}))
    if 'pattern' in rule and isinstance(value, str) and not re.fullmatch(rule['pattern'], value):
        raise Bad(f'clé « {key} » : valeur invalide ({value[:80]!r})')


def check(data, schema):
    if not isinstance(data, dict):
        raise Bad('fichier de réglages : un objet {..} est attendu')
    props = schema['properties']
    for key in schema.get('required', []):
        if key not in data:
            raise Bad(f'clé « {key} » : manquante')
    for key, value in data.items():
        if key not in props:
            raise Bad(f'clé « {key} » : inconnue (version 1)')
        check_value(key, value, props[key])
    # The schema's allOf, by hand.
    if data.get('domaine') and not data.get('operateurs'):
        raise Bad('clé « operateurs » : au moins une adresse avec un domaine')
    if data.get('relais') and not data.get('domaine'):
        raise Bad('clé « domaine » : un relais demande un domaine')


def normal(data, schema):
    props = schema['properties']
    v = {k: data.get(k, props[k].get('default', '')) for k in props if k not in ('$schema', 'version')}
    v['operateurs'] = list(v['operateurs'] or [])
    v['mode'] = 'local' if not v['domaine'] else ('relay' if v['relais'] else 'direct')
    host = re.sub(r'[^a-z0-9-]', '', re.sub(r'[ ._]', '-', v['nom'].lower())).strip('-')[:63]
    v['hote'] = host or 'clavarium'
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
            print(f'clé inconnue : {argv[3]}', file=sys.stderr)
            return 64
        x = v[argv[3]]
        print(','.join(x) if isinstance(x, list) else x)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
