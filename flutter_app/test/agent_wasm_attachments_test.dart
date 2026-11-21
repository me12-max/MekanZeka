import 'package:mekanzeka_app/application/services/agent_service.dart' show AgentMessageAttachment;
import 'package:mekanzeka_app/application/services/agent_audit_format.dart';
import 'package:mekanzeka_app/application/services/agent_wasm_attachments.dart';
import 'package:flutter_test/flutter_test.dart';

const _wasm = [
  0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
  0x07, 0x08, 0x01, 0x04, 0x6d, 0x61, 0x69, 0x6e, 0x00, 0x00, // "main" func
];

AgentMessageAttachment _att(String name, [String? path = '/ws/attachments/x']) =>
    AgentMessageAttachment(name: name, path: path, sizeBytes: 10);

void main() {
  late List<String> calls;
  late AgentWasmRegistrar reg;

  setUp(() {
    calls = [];
    reg = AgentWasmRegistrar(
      readBytes: (_) async => _wasm,
      upload: (b) async {
        calls.add('upload:${b.length}');
        return 'abc123';
      },
      register: ({required name, required hash, required entrypoint, required timeoutMs}) async {
        calls.add('register:$name:$hash:$entrypoint:$timeoutMs');
      },
    );
  });

  test('non-wasm or path-less attachments are ignored', () async {
    expect(await reg.registerIfWasm(_att('notes.txt')), isNull);
    expect(await reg.registerIfWasm(_att('a.wasm', null)), isNull);
    expect(calls, isEmpty);
  });

  test('wasm attachment is uploaded then registered with detected entrypoint',
      () async {
    final r = await reg.registerIfWasm(_att('Calculator.WASM'));
    expect(r!.tool!.name, 'calculator');
    expect(r.tool!.entrypoint, 'main');
    expect(calls, ['upload:${_wasm.length}', 'register:calculator:abc123:main:30000']);
  });

  test('invalid wasm reports a failure and never uploads', () async {
    final bad = AgentWasmRegistrar(
      readBytes: (_) async => [1, 2, 3, 4, 5, 6, 7, 8],
      upload: (_) async => fail('must not upload'),
      register: ({required name, required hash, required entrypoint, required timeoutMs}) async =>
          fail('must not register'),
    );
    final r = await bad.registerIfWasm(_att('x.wasm'));
    expect(r!.tool, isNull);
    expect(r.error, isNotEmpty);
  });

  test('backend failure is reported, not thrown', () async {
    final failing = AgentWasmRegistrar(
      readBytes: (_) async => _wasm,
      upload: (_) async => throw StateError('boom'),
      register: ({required name, required hash, required entrypoint, required timeoutMs}) async {},
    );
    final r = await failing.registerIfWasm(_att('x.wasm'));
    expect(r!.tool, isNull);
    expect(r.error, contains('boom'));
  });

  test('objective notes list tools and survive parseObjective round-trip', () async {
    final results = await reg.registerAll([_att('calc.wasm'), _att('a.txt')]);
    expect(results, hasLength(1));
    const base = 'run it\n\nAttached files (copied into the workspace; read them with workspace tools using these relative paths):\n- calc.wasm: attachments/calc.wasm';
    final objective = appendWasmToolNotes(base, results);
    expect(objective, contains('tool "calc"'));
    expect(objective, contains('entrypoint: main'));
    final parsed = parseObjective(objective);
    expect(parsed.text, 'run it');
    expect(parsed.attachments, ['calc.wasm']);
  });

  test('no results leaves the objective untouched', () {
    expect(appendWasmToolNotes('hello', const []), 'hello');
  });
}
