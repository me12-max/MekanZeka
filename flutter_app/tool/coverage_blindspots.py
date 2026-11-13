#!/usr/bin/env python3
"""Kapsam körlükleri: `flutter test --coverage` yalnızca testlerin yüklediği
dosyaları raporlar; hiçbir testin dokunmadığı dosyalar yüzdeye hiç girmez.
Bu betik bu dosyaları listeler. Yalnızca bilgilendirir, asla başarısız olmaz.

  python3 tool/coverage_blindspots.py [coverage/lcov.info]
"""
import os
import sys

lcov = sys.argv[1] if len(sys.argv) > 1 else 'coverage/lcov.info'
try:
    covered = set()
    with open(lcov, encoding='utf-8', errors='replace') as fh:
        for line in fh:
            if line.startswith('SF:'):
                path = line[3:].strip()
                if os.path.isabs(path):
                    path = os.path.relpath(path)
                covered.add(os.path.normpath(path))

    rust = os.path.join('lib', 'src', 'rust')

    def excluded(p):
        base = os.path.basename(p)
        return (p.startswith(rust) or base.endswith(('.g.dart', '.freezed.dart'))
                or base.startswith('app_localizations'))

    missing = []
    for root, _, files in os.walk('lib'):
        for name in files:
            if not name.endswith('.dart'):
                continue
            p = os.path.normpath(os.path.join(root, name))
            if excluded(p) or p in covered:
                continue
            with open(p, encoding='utf-8', errors='replace') as fh:
                n = sum(1 for l in fh if l.strip() and not l.strip().startswith('//'))
            missing.append((n, p))

    missing.sort(reverse=True)
    total = sum(n for n, _ in missing)
    print(f'Kapsam körlüğü: {len(missing)} dosya / ~{total} satır hiçbir test tarafından '
          f'yüklenmiyor (yukarıdaki yüzdenin DIŞINDA).')
    for n, p in missing[:15]:
        print(f'  {n:5d}  {p}')
    if len(missing) > 15:
        print(f'  … ve {len(missing) - 15} dosya daha')
except Exception as e:  # bilgilendirici araç: asla CI'yı kırmaz
    print(f'coverage_blindspots atlandı: {e}')
