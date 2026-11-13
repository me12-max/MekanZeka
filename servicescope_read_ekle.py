#!/usr/bin/env python3
"""ServiceScope'a `read` ekler (idempotent). Repo kökünde:

    python3 servicescope_read_ekle.py

Neden: bazı ekranlar `ServiceScope.read(context)` çağırıyor (initState gibi
`dependOn…` çağrısının yasak olduğu yerlerde güvenli okuma); sınıfta bu metot
yoksa 'The method read isn't defined for the type ServiceScope' hatası çıkar.
"""
import pathlib
import sys

p = pathlib.Path('flutter_app/lib/application/service_scope.dart')
if not p.exists():
    sys.exit(f'HATA: {p} bulunamadı (repo kökünde misiniz?)')
s = p.read_text(encoding='utf-8')
if 'static ServiceLocator read(' in s:
    print('= zaten var: ServiceScope.read')
    sys.exit(0)

anchor = '  static ServiceLocator? maybeOf(BuildContext context) {'
if s.count(anchor) != 1:
    sys.exit(f'HATA: beklenen satır {s.count(anchor)} kez bulundu (1 olmalı): {anchor}')

method = '''  /// Abonelik kaydetmeden okur. `initState` gibi `dependOn…` çağrısının
  /// yasak olduğu yerlerde (debug'da "called before initState() completed"
  /// hatası verir; release'te kontrol kalktığı için fark edilmez) kullanın.
  /// Servis kümesi uygulama ömrü boyunca değişmediğinden abonelik gerekmez.
  static ServiceLocator read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ServiceScope>();
    assert(scope != null, 'ServiceScope not found — wrap app with ServiceScope');
    return scope!.services;
  }

'''
p.write_text(s.replace(anchor, method + anchor), encoding='utf-8')
print('✓ ServiceScope.read eklendi')
