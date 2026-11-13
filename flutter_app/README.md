# CI hotfix — analyze error=0

## Kök neden

1. **`ai_settings_provider_card.dart`** — sınıf kapanış `}` eksikti → `expected_token` / Can't find `}`
2. **Test "2 failed"** — gerçek assertion değil; aynı syntax hatası yüzünden `shortcut_bindings_test` ve `chat_history_prompt_test` **compile** edemedi
3. (Önceki koşu) **`remote_screen` / `wasm_module_screen`** — `const SizedBox` + `AetherThemeTokens.of(context)` → `const_eval_method_invocation`

## Kurulum

```bash
cd flutter_app

cp path/to/ci_hotfix/ai/ai_settings_provider_card.dart \
   lib/features/ai_providers/presentation/
# split dosyalar zaten push'landıysa atla; değilse:
cp path/to/ci_hotfix/ai/ai_settings_*.dart \
   lib/features/ai_providers/presentation/

cp path/to/ci_hotfix/remote/remote_screen.dart \
   lib/features/remote/presentation/
cp path/to/ci_hotfix/wasm/wasm_module_screen.dart \
   lib/features/wasm/presentation/

bash tool/check_analyze.sh lib
flutter test
```

Commit:
```
fix(ui): close provider card class; drop const on themed CPI
```
