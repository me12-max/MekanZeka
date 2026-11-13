part of 'ai_settings_screen.dart';

class _ProviderCard extends StatefulWidget {
  final AiProviderInfo info;
  final bool isEnabled;
  final bool isActive;
  final VoidCallback onChanged;

  const _ProviderCard({
    required this.info,
    required this.isEnabled,
    required this.isActive,
    required this.onChanged,
  });

  @override
  State<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends State<_ProviderCard> {
  final _keyCtrl = TextEditingController();
  final _baseUrlCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();

  bool _obscure = true;
  // Kayıtlı anahtar UI'a yazılmaz; yalnızca bellekte tutulur.
  String? _storedKey;
  late String _model;
  List<AiModelOption> _modelOptions = const [];

  bool _expanded = false;
  bool _saving = false;
  bool _fetchingModels = false;

  bool _testing = false;
  bool? _testOk;
  String _testMsg = '';

  @override
  void initState() {
    super.initState();
    _model = widget.info.defaultModel;
    _modelOptions = widget.info.modelOptions;
    _modelCtrl.text = _model;
    _baseUrlCtrl.text = widget.info.defaultBaseUrl;
    _expanded = !widget.isEnabled; // henüz kurulmamışsa açık başlasın
    _loadExisting();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _baseUrlCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  bool get _hasStoredKey => (_storedKey ?? '').isNotEmpty;

  /// Kullanıcı yeni anahtar yazdıysa onu, yoksa kayıtlı anahtarı kullan.
  String get _effectiveKey {
    final typed = _keyCtrl.text.trim();
    return typed.isNotEmpty ? typed : (_storedKey ?? '');
  }

  Future<void> _loadExisting() async {
    final cfg = await AiProviderService.loadConfig(widget.info.id);
    if (!mounted) return;
    if (cfg != null) {
      setState(() {
        _storedKey = cfg.apiKey;
        _baseUrlCtrl.text = cfg.baseUrl ?? widget.info.defaultBaseUrl;
        _model = cfg.model;
        _modelCtrl.text = cfg.model;
      });
    }
    if (widget.info.id == 'ollama') {
      _fetchOllamaModels(silent: true);
    } else if (widget.info.needsApiKey && (cfg?.apiKey?.isNotEmpty ?? false)) {
      _fetchCloudModels(silent: true);
    }
  }

  /// Model listesi alfabetik sıralı geliyor (bkz. AiModelCatalog._dedupeAndSort)
  /// — bu yüzden ilk sırada isim olarak "A" ile başlayan deneysel/preview
  /// bir model çıkabilir (gözlemlenen gerçek örnek: Gemini'nin
  /// "Antigravity..." modeli). `models.first` yerine "hızlı/genel" katman
  /// isimlerini (flash/mini/haiku) tercih eden, deneysel görünenleri
  /// (preview/exp) eleyen bir varsayılan seçiyoruz. Hiçbiri uymazsa
  /// eski davranışa (ilk model) düşülür.
  AiModelOption _pickDefaultModel(List<AiModelOption> models) {
    bool looksExperimental(AiModelOption m) {
      final id = m.value.toLowerCase();
      return id.contains('preview') || id.contains('exp');
    }

    bool isFastTier(AiModelOption m) {
      final id = m.value.toLowerCase();
      return id.contains('flash') || id.contains('mini') || id.contains('haiku');
    }

    final stableFast =
        models.where((m) => isFastTier(m) && !looksExperimental(m));
    if (stableFast.isNotEmpty) return stableFast.first;

    final anyStable = models.where((m) => !looksExperimental(m));
    if (anyStable.isNotEmpty) return anyStable.first;

    return models.first;
  }

  Future<void> _fetchCloudModels({bool silent = false}) async {
    final key = _effectiveKey;
    if (key.isEmpty) {
      if (!silent) _showSnack(context.l10n.enterApiKeyFirst, isError: true);
      return;
    }

    setState(() => _fetchingModels = true);
    try {
      final models = await AiProviderService.discoverModels(
        providerId: widget.info.id,
        apiKey: key,
      );
      if (!mounted) return;

      setState(() {
        _modelOptions = models;
        if (models.isNotEmpty &&
            (_model.isEmpty || !models.any((m) => m.value == _model))) {
          _model = _pickDefaultModel(models).value;
          _modelCtrl.text = _model;
        }
        _fetchingModels = false;
      });

      if (!silent && models.isEmpty) {
        _showSnack(context.l10n.noChatModels,
            isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _fetchingModels = false);
      if (!silent) {
        _showSnack('Model listesi alınamadı: ${userFacingError(e, context.l10n)}', isError: true);
      }
    }
  }

  Future<void> _fetchOllamaModels({bool silent = false}) async {
    final host = _baseUrlCtrl.text.trim();
    if (host.isEmpty) return;
    setState(() => _fetchingModels = true);
    try {
      final models = await AiProviderService.listOllamaModels(host);
      if (!mounted) return;
      setState(() {
        _modelOptions = models
            .map((m) => AiModelOption(m, m, providerId: 'ollama'))
            .toList(growable: false);
        if (models.isNotEmpty && !models.contains(_model)) {
          _model = models.first;
        }
        _fetchingModels = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _fetchingModels = false);
      if (!silent) {
        _showSnack('Ollama sunucusuna ulaşılamadı: $host', isError: true);
      }
    }
  }

  Future<void> _save() async {
    final info = widget.info;
    if (info.needsApiKey && _effectiveKey.isEmpty) {
      _showSnack(context.l10n.apiKeyHint, isError: true);
      return;
    }

    if (_model.trim().isEmpty) {
      if (_modelOptions.isNotEmpty) {
        _model = _modelOptions.first.value;
      } else {
        _showSnack(
          info.needsApiKey
              ? context.l10n.selectModelAfterFetch
              : context.l10n.modelNameHint,
          isError: true,
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await AiProviderService.save(
        providerId: info.id,
        apiKey: info.needsApiKey ? _effectiveKey : null,
        baseUrl: info.needsBaseUrl ? _baseUrlCtrl.text.trim() : null,
        model: _model,
      );
      if (!mounted) return;
      if (info.needsApiKey) {
        _storedKey = _effectiveKey;
        _keyCtrl.clear();
      }
      _showSnack('✅ ${info.displayName} kaydedildi');
      widget.onChanged();
      setState(() => _expanded = false);
    } catch (e) {
      _showSnack('Kaydedilemedi: ${userFacingError(e, context.l10n)}', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    await AiProviderService.remove(widget.info.id);
    if (!mounted) return;
    setState(() {
      _keyCtrl.clear();
      _storedKey = null;
      _testOk = null;
      _testMsg = '';
      _expanded = true;
    });
    widget.onChanged();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testOk = null;
      _testMsg = '';
    });
    try {
      final result = await AiProviderService.testProvider(widget.info.id);
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testOk = true;
        _testMsg = result.substring(0, result.length > 80 ? 80 : result.length);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testOk = false;
        _testMsg = userFacingError(e, context.l10n);
      });
    }
  }

  void _showSnack(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: isError ? (Theme.of(context).brightness == Brightness.light ? AetherLightStatus.danger : AetherStatus.danger) : (Theme.of(context).brightness == Brightness.light ? AetherLightStatus.success : AetherStatus.success),
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  Widget build(BuildContext context) {

    final info = widget.info;

    return Container(
      decoration: BoxDecoration(
        color: AetherThemeTokens.of(context).panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: widget.isActive ? AetherThemeTokens.of(context).accent.withOpacity(0.5) : AetherThemeTokens.of(context).border,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Row(children: [
                      Text(info.displayName,
                          style: TextStyle(
                              color: AetherThemeTokens.of(context).textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14)),
                      if (widget.isActive) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AetherThemeTokens.of(context).accent.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(context.l10n.active.toUpperCase(),
                              style: TextStyle(
                                  color: AetherThemeTokens.of(context).accent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ] else if (widget.isEnabled) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.check_circle,
                            color: (Theme.of(context).brightness == Brightness.light ? AetherLightStatus.success : AetherStatus.success), size: 14),
                      ],
                    ]),
                  ),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: AetherThemeTokens.of(context).textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _ProviderForm(
                info: info,
                keyCtrl: _keyCtrl,
                baseUrlCtrl: _baseUrlCtrl,
                modelCtrl: _modelCtrl,
                model: _model,
                modelOptions: _modelOptions,
                hasStoredKey: _hasStoredKey,
                obscure: _obscure,
                saving: _saving,
                testing: _testing,
                fetchingModels: _fetchingModels,
                isEnabled: widget.isEnabled,
                testOk: _testOk,
                testMsg: _testMsg,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                onModelChanged: (v) {
                  final next = v.trim().isEmpty ? widget.info.defaultModel : v.trim();
                  setState(() => _model = next);
                  if (_modelCtrl.text != v) _modelCtrl.text = v;
                },
                onFetchCloudModels: () => _fetchCloudModels(),
                onFetchOllamaModels: () => _fetchOllamaModels(),
                onSave: _save,
                onTest: _test,
                onRemove: _remove,
              ),
            ),
        ],
      ),
    );
  }
}
