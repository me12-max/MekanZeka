/// WASM ikili dosyalarından dışa aktarılan (export) adları okur.
///
/// Agent'a araç olarak kaydedilen bir modülün hangi giriş noktasıyla
/// çalıştırılacağını (`main`, `run`, `_start` …) kullanıcıya sormadan
/// seçebilmek için kullanılır. Yalnızca "export" bölümünü okur; modülü
/// doğrulamaz ya da çalıştırmaz.
library;

import 'dart:convert' show Utf8Decoder;

/// Agent hedef metnindeki WASM araç notlarının başlangıç işareti. Oturum geri
/// yüklenirken (`parseObjective`) bu işaretten sonrası kullanıcı metni/ek
/// sayılmaz.
const String kWasmNotesMarker = '--- WASM tools ---';

/// WASM dış tanım türleri (spec: externval kinds).
enum WasmExportKind { function, table, memory, global, tag, unknown }

class WasmExport {
  const WasmExport(this.name, this.kind);

  final String name;
  final WasmExportKind kind;

  bool get isFunction => kind == WasmExportKind.function;

  @override
  String toString() => '$name (${kind.name})';
}

const List<int> _magic = [0x00, 0x61, 0x73, 0x6d];
const List<int> _versionCore = [0x01, 0x00, 0x00, 0x00];
const int _exportSectionId = 7;

/// [bytes] içindeki export'ları döner. Geçersiz ya da desteklenmeyen
/// (ör. component-model) ikili için [FormatException] fırlatır.
List<WasmExport> parseWasmExports(List<int> bytes) {
  if (bytes.length < 8) {
    throw const FormatException('WASM dosyası çok kısa.');
  }
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != _magic[i]) {
      throw const FormatException('Geçerli bir WASM dosyası değil.');
    }
  }
  for (var i = 0; i < 4; i++) {
    if (bytes[4 + i] != _versionCore[i]) {
      throw const FormatException(
        'Desteklenmeyen WASM sürümü (component-model değil, core modül gerekli).',
      );
    }
  }

  final r = _Reader(bytes, 8);
  while (!r.atEnd) {
    final id = r.byte();
    final size = r.leb();
    final end = r.pos + size;
    if (end > bytes.length) {
      throw const FormatException('WASM bölüm boyutu dosya sınırını aşıyor.');
    }
    if (id == _exportSectionId) {
      return _readExports(_Reader(bytes, r.pos, end));
    }
    r.pos = end;
  }
  return const [];
}

List<WasmExport> _readExports(_Reader r) {
  final count = r.leb();
  final out = <WasmExport>[];
  for (var i = 0; i < count; i++) {
    final nameLen = r.leb();
    final name = r.utf8(nameLen);
    final kind = switch (r.byte()) {
      0x00 => WasmExportKind.function,
      0x01 => WasmExportKind.table,
      0x02 => WasmExportKind.memory,
      0x03 => WasmExportKind.global,
      0x04 => WasmExportKind.tag,
      _ => WasmExportKind.unknown,
    };
    r.leb(); // index
    out.add(WasmExport(name, kind));
  }
  return out;
}

/// Sık kullanılan giriş noktası adları, öncelik sırasıyla.
const List<String> kPreferredEntrypoints = [
  'main',
  'run',
  '_start',
  'start',
  'execute',
  'handle',
];

/// Çalıştırılacak giriş noktasını seçer: tercih listesi, yoksa ilk fonksiyon.
/// Hiç fonksiyon export'u yoksa `null`.
String? pickEntrypoint(Iterable<WasmExport> exports) {
  final funcs = [for (final e in exports) if (e.isFunction) e.name];
  if (funcs.isEmpty) return null;
  for (final preferred in kPreferredEntrypoints) {
    if (funcs.contains(preferred)) return preferred;
  }
  return funcs.first;
}

/// Dosya adından agent araç adı üretir: küçük harf, `[a-z0-9_]`, en çok 48
/// karakter, rakamla başlamaz, boş kalmaz.
String agentScriptNameFor(String fileName) {
  var base = fileName.trim();
  final dot = base.lastIndexOf('.');
  if (dot > 0) base = base.substring(0, dot);
  base = base
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty) base = 'wasm_script';
  if (RegExp(r'^[0-9]').hasMatch(base)) base = 'wasm_$base';
  if (base.length > 48) base = base.substring(0, 48).replaceAll(RegExp(r'_+$'), '');
  return base;
}

class _Reader {
  _Reader(this.bytes, this.pos, [int? end]) : end = end ?? bytes.length;

  final List<int> bytes;
  final int end;
  int pos;

  bool get atEnd => pos >= end;

  int byte() {
    if (pos >= end) throw const FormatException('WASM beklenmedik şekilde bitti.');
    return bytes[pos++];
  }

  /// Unsigned LEB128 (en çok 32 bit).
  int leb() {
    var result = 0;
    var shift = 0;
    while (true) {
      final b = byte();
      result |= (b & 0x7f) << shift;
      if (b & 0x80 == 0) return result;
      shift += 7;
      if (shift > 35) throw const FormatException('Geçersiz LEB128 değeri.');
    }
  }

  String utf8(int length) {
    if (length < 0 || pos + length > end) {
      throw const FormatException('WASM ad uzunluğu sınırı aşıyor.');
    }
    final slice = bytes.sublist(pos, pos + length);
    pos += length;
    try {
      return const Utf8Decoder(allowMalformed: false).convert(slice);
    } on FormatException {
      throw const FormatException('WASM export adı geçerli UTF-8 değil.');
    }
  }
}
