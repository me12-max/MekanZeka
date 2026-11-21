part of 'wasm_module_screen.dart';

class WasmModule {
  final String hash;
  final int    size;
  final String filename;
  final int    uploadedAt; // ms epoch

  const WasmModule({
    required this.hash,
    required this.size,
    required this.filename,
    required this.uploadedAt,
  });

  Map<String, dynamic> toJson() => {
    'hash': hash, 'size': size,
    'filename': filename, 'uploadedAt': uploadedAt,
  };

  factory WasmModule.fromJson(Map<String, dynamic> j) => WasmModule(
    hash: j['hash'] as String,
    size: j['size'] as int,
    filename: j['filename'] as String,
    uploadedAt: j['uploadedAt'] as int,
  );
}

const _prefsKey = 'mekanzeka_wasm_modules';

// ── Ekran ─────────────────────────────────────────────────

