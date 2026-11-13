#!/usr/bin/env python3
"""ARB → Dart yerelleştirme üreticisi (bağımlılıksız, SDK gerektirmez).

Kaynak gerçeği: lib/l10n/app_en.arb (meta/placeholder tipleri) ve app_tr.arb.
Üretilen: app_localizations.dart, app_localizations_en.dart, app_localizations_tr.dart.

  python3 tool/l10n_gen.py           # dosyaları yeniden üretir
  python3 tool/l10n_gen.py --check   # güncel değilse 1 ile çıkar (CI)

Kurallar: placeholder'sız anahtarlar `String get x`, placeholder'lılar
`String x(Tip a, ...)`; her grup kendi içinde alfabetik. Placeholder sırası
metindeki ilk görünme sırasıdır.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
L10N = ROOT / 'lib' / 'l10n'
LOCALES = ['en', 'tr']
PH = re.compile(r'\{(\w+)\}')


def load(locale):
    return json.loads((L10N / f'app_{locale}.arb').read_text(encoding='utf-8'))


def keys_of(arb):
    return [k for k in arb if not k.startswith('@')]


def placeholders(en, key, text):
    names = []
    for m in PH.finditer(text):
        if m.group(1) not in names:
            names.append(m.group(1))
    meta = en.get('@' + key, {}).get('placeholders', {})
    out = []
    for n in names:
        if n not in meta:
            raise SystemExit(f'HATA: {key}: "{n}" için @{key}.placeholders yok')
        out.append((meta[n].get('type', 'String'), n))
    return out


def dart_literal(text, names):
    out = []
    i = 0
    while i < len(text):
        ch = text[i]
        if ch == '{':
            m = PH.match(text, i)
            if m and m.group(1) in names:
                nxt = text[m.end():m.end() + 1]
                if nxt and (nxt.isalnum() or nxt == '_'):
                    out.append('${' + m.group(1) + '}')
                else:
                    out.append('$' + m.group(1))
                i = m.end()
                continue
        if ch == '\\':
            out.append('\\\\')
        elif ch == "'":
            out.append("\\'")
        elif ch == '\n':
            out.append('\\n')
        elif ch == '$':
            out.append('\\$')
        else:
            out.append(ch)
        i += 1
    return "'" + ''.join(out) + "'"


def split_keys(en, keys):
    plain, withph = [], []
    for k in keys:
        (withph if PH.search(en[k]) else plain).append(k)
    return sorted(plain), sorted(withph)


def render():
    arbs = {l: load(l) for l in LOCALES}
    en = arbs['en']
    ek, tk = keys_of(en), keys_of(arbs['tr'])
    if set(ek) != set(tk):
        diff = sorted(set(ek) ^ set(tk))
        raise SystemExit('HATA: en/tr anahtarları uyuşmuyor: ' + ', '.join(diff))
    plain, withph = split_keys(en, ek)

    def sig(k):
        ph = placeholders(en, k, en[k])
        return ', '.join(f'{t} {n}' for t, n in ph)

    files = {}
    # Soyut sınıf: başlık ve alt bilgi mevcut dosyadan alınır (sabit kısımlar).
    cur = (L10N / 'app_localizations.dart').read_text(encoding='utf-8')
    lines = cur.split('\n')
    first = next(i for i, l in enumerate(lines) if l.startswith('  String get '))
    last = max(i for i, l in enumerate(lines)
               if re.match(r'  String (get )?\w+', l))
    body = [f'  String get {k};' for k in plain]
    body += [f'  String {k}({sig(k)});' for k in withph]
    files['app_localizations.dart'] = '\n'.join(
        lines[:first] + body + lines[last + 1:])

    for loc in LOCALES:
        arb = arbs[loc]
        cls = 'AppLocalizations' + loc.capitalize()
        out = ["import 'app_localizations.dart';", '',
               f'class {cls} extends AppLocalizations {{',
               f"  {cls}([super.localeName = '{loc}']);", '']
        for k in plain:
            out += ['  @override', f'  String get {k} => {dart_literal(arb[k], [])};']
        for k in withph:
            names = [n for _, n in placeholders(en, k, en[k])]
            out += ['  @override', f'  String {k}({sig(k)}) => {dart_literal(arb[k], names)};']
        out.append('}')
        files[f'app_localizations_{loc}.dart'] = '\n'.join(out) + '\n'
    return files


def main():
    files = render()
    check = '--check' in sys.argv
    bad = []
    for name, text in files.items():
        p = L10N / name
        if check:
            if not p.exists() or p.read_text(encoding='utf-8') != text:
                bad.append(name)
        else:
            p.write_text(text, encoding='utf-8')
    if check:
        if bad:
            print('l10n güncel değil → python3 tool/l10n_gen.py çalıştırın:', ', '.join(bad))
            sys.exit(1)
        print('l10n OK (ARB ↔ Dart senkron).')
    else:
        print('Üretildi:', ', '.join(files))


if __name__ == '__main__':
    main()
