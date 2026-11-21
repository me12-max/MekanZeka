part of 'script_editor_screen.dart';

class _Template {
  final String name;
  final String code;
  const _Template(this.name, this.code);
}

const _watTemplates = [
  _Template('Merhaba Dünya', r'''(module
  ;; Basit bir sayı döndüren WASM modülü
  (func $run (export "run") (result i32)
    i32.const 42
  )
)'''),
  _Template('Toplama', r'''(module
  ;; İki i32 sayıyı topla
  (func $add (export "add")
    (param $a i32) (param $b i32)
    (result i32)
    local.get $a
    local.get $b
    i32.add
  )

  (func $run (export "run") (result i32)
    i32.const 10
    i32.const 32
    call $add
  )
)'''),
  _Template('Fibonacci', r'''(module
  (func $fib (export "fib")
    (param $n i32) (result i32)
    (if (result i32) (i32.le_s (local.get $n) (i32.const 1))
      (then (local.get $n))
      (else
        (i32.add
          (call $fib (i32.sub (local.get $n) (i32.const 1)))
          (call $fib (i32.sub (local.get $n) (i32.const 2)))
        )
      )
    )
  )

  (func $run (export "run") (result i32)
    ;; fib(10) = 55
    i32.const 10
    call $fib
  )
)'''),
  _Template('Bellek Kullanımı', r'''(module
  (memory (export "memory") 1)
  (data (i32.const 0) "MekanZeka\00")

  (func $run (export "run") (result i32)
    ;; Belleğin 0. byte'ını oku ("A" = 65)
    i32.const 0
    i32.load8_u
  )
)'''),
];

const _jsonTemplates = [
  _Template('Basit Görev', '''{
  "name": "basit-gorev",
  "version": "1.0.0",
  "entrypoint": "run",
  "timeout_ms": 30000,
  "steps": [
    {
      "id": "adim1",
      "type": "wasm_call",
      "function": "run",
      "input": {}
    }
  ]
}'''),
  _Template('Zincirleme Görev', '''{
  "name": "zincirleme",
  "version": "1.0.0",
  "entrypoint": "pipeline",
  "steps": [
    {
      "id": "veri-hazirla",
      "type": "wasm_call",
      "function": "prepare",
      "input": { "source": "local" }
    },
    {
      "id": "isle",
      "type": "wasm_call",
      "function": "process",
      "depends_on": ["veri-hazirla"],
      "input": { "mode": "fast" }
    },
    {
      "id": "kaydet",
      "type": "wasm_call",
      "function": "save",
      "depends_on": ["isle"]
    }
  ]
}'''),
  _Template('AI Çıkarım', '''{
  "name": "ai-inference",
  "version": "1.0.0",
  "entrypoint": "infer",
  "model": {
    "backend": "wasmi",
    "precision": "fp32"
  },
  "steps": [
    {
      "id": "on-isle",
      "type": "wasm_call",
      "function": "preprocess"
    },
    {
      "id": "cikarim",
      "type": "wasm_call",
      "function": "infer",
      "depends_on": ["on-isle"]
    }
  ]
}'''),
];

const _watKey  = 'script_editor_wat';
const _jsonKey = 'script_editor_json';

// ── Ekran ─────────────────────────────────────────────────

