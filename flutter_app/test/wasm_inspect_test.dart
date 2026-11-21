import 'package:mekanzeka_app/core/wasm_inspect.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minimal çekirdek modül: [özel bölüm] + export bölümü (add: func, memory: mem).
List<int> _module({List<int>? exportSection, bool withCustom = true}) => [
      0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
      if (withCustom) ...[0x00, 0x03, 0x01, 0x78, 0x00],
      if (exportSection != null) ...exportSection,
    ];

const _exports = [
  0x07, 0x10, // section id 7, size 16
  0x02, // 2 export
  0x03, 0x61, 0x64, 0x64, 0x00, 0x00, // "add" func #0
  0x06, 0x6d, 0x65, 0x6d, 0x6f, 0x72, 0x79, 0x02, 0x00, // "memory" mem #0
];

void main() {
  group('parseWasmExports', () {
    test('reads exports and skips other sections', () {
      final e = parseWasmExports(_module(exportSection: _exports));
      expect(e.map((x) => x.name), ['add', 'memory']);
      expect(e[0].kind, WasmExportKind.function);
      expect(e[1].kind, WasmExportKind.memory);
    });

    test('module without an export section returns empty', () {
      expect(parseWasmExports(_module()), isEmpty);
    });

    test('rejects wrong magic, short input and component-model version', () {
      expect(() => parseWasmExports([1, 2, 3]), throwsFormatException);
      expect(
        () => parseWasmExports([0x7f, 0x45, 0x4c, 0x46, 1, 0, 0, 0]),
        throwsFormatException,
      );
      expect(
        () => parseWasmExports([0x00, 0x61, 0x73, 0x6d, 0x0d, 0x00, 0x01, 0x00]),
        throwsFormatException,
      );
    });

    test('truncated / lying section sizes throw instead of crashing', () {
      final bad = _module(exportSection: [0x07, 0x7f, 0x01], withCustom: false);
      expect(() => parseWasmExports(bad), throwsFormatException);
      final cut = _module(exportSection: _exports.sublist(0, 8), withCustom: false);
      expect(() => parseWasmExports(cut), throwsFormatException);
    });
  });

  group('pickEntrypoint', () {
    WasmExport f(String n) => WasmExport(n, WasmExportKind.function);

    test('prefers well-known names in order', () {
      expect(pickEntrypoint([f('zeta'), f('run'), f('main')]), 'main');
      expect(pickEntrypoint([f('zeta'), f('_start')]), '_start');
    });

    test('falls back to the first function, ignoring non-functions', () {
      expect(
        pickEntrypoint([
          const WasmExport('memory', WasmExportKind.memory),
          f('calc'),
          f('other'),
        ]),
        'calc',
      );
    });

    test('null when no function is exported', () {
      expect(
        pickEntrypoint([const WasmExport('memory', WasmExportKind.memory)]),
        isNull,
      );
    });
  });

  group('agentScriptNameFor', () {
    test('sanitizes file names', () {
      expect(agentScriptNameFor('calculator.wasm'), 'calculator');
      expect(agentScriptNameFor('My Calc-v2.WASM'), 'my_calc_v2');
      expect(agentScriptNameFor('çalıştır.wasm'), 'al_t_r');
      expect(agentScriptNameFor('123.wasm'), 'wasm_123');
      expect(agentScriptNameFor('...wasm'), 'wasm_script');
      expect(agentScriptNameFor('a' * 80 + '.wasm').length, 48);
    });
  });
}
