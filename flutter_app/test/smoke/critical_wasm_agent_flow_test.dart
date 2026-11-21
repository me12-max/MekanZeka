import 'package:mekanzeka_app/application/services/agent_service.dart'
    show AgentMessageAttachment;
import 'package:mekanzeka_app/application/services/agent_wasm_attachments.dart';
import 'package:flutter_test/flutter_test.dart';

/// Critical path: .wasm attachment → upload → register tool → objective notes.
const _wasm = [
  0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
  0x07, 0x08, 0x01, 0x04, 0x6d, 0x61, 0x69, 0x6e, 0x00, 0x00, // "main"
];

AgentMessageAttachment _att(String name, [String? path = '/ws/attachments/x']) =>
    AgentMessageAttachment(name: name, path: path, sizeBytes: 10);

void main() {
  test('story: wasm upload → register → objective annotation', () async {
    final calls = <String>[];
    final reg = AgentWasmRegistrar(
      readBytes: (_) async => _wasm,
      upload: (b) async {
        calls.add('upload:${b.length}');
        return 'hash-1';
      },
      register: ({
        required name,
        required hash,
        required entrypoint,
        required timeoutMs,
      }) async {
        calls.add('register:$name:$hash:$entrypoint');
      },
    );

    final result = await reg.registerIfWasm(_att('calc.wasm'));
    expect(result, isNotNull);
    expect(result!.tool, isNotNull);
    expect(result.tool!.entrypoint, 'main');
    expect(calls, [
      'upload:${_wasm.length}',
      'register:calc:hash-1:main',
    ]);

    final objective = appendWasmToolNotes('run the calculator', [result]);
    expect(objective, contains('run the calculator'));
    expect(objective, contains('tool "calc"'));
    expect(objective, contains('entrypoint: main'));
  });

  test('story: invalid wasm never uploads', () async {
    final reg = AgentWasmRegistrar(
      readBytes: (_) async => [1, 2, 3, 4, 5, 6, 7, 8],
      upload: (_) async => fail('must not upload'),
      register: ({
        required name,
        required hash,
        required entrypoint,
        required timeoutMs,
      }) async =>
          fail('must not register'),
    );
    final r = await reg.registerIfWasm(_att('bad.wasm'));
    expect(r!.tool, isNull);
    expect(r.error, isNotEmpty);
  });

  test('story: upload failure is soft-fail', () async {
    final reg = AgentWasmRegistrar(
      readBytes: (_) async => _wasm,
      upload: (_) async => throw StateError('network down'),
      register: ({
        required name,
        required hash,
        required entrypoint,
        required timeoutMs,
      }) async {},
    );
    final r = await reg.registerIfWasm(_att('x.wasm'));
    expect(r!.tool, isNull);
    expect(r.error, contains('network down'));
  });
}
