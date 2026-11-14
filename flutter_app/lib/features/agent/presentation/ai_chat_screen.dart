// ============================================================
// flutter_app/lib/screens/ai_chat_screen.dart
// Haziran 2026 — Genel AI Sohbet ekranı
//
// ÖNCE (Sprint 4): doğrudan GeminiService ile Gemini'ye bağlanıyordu.
//
// SONRA: kullanıcının Ayarlar'da AKTİF ettiği provider'ı kullanır
// (Anthropic/OpenAI/Gemini/Ollama) — aether.aiChat() üzerinden Rust
// ProviderRouter'a gider. Hangi model yanıt verir, kullanıcının
// seçimine bağlıdır.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/app_error.dart';
import '../../ai_providers/data/ai_provider_service.dart';
import '../../ai_providers/presentation/ai_settings_screen.dart';
import 'agent_screen.dart' show AgentScreen;
import '../domain/chat_to_agent.dart';
import '../../../ui/design/aether_theme.dart';
import '../../../l10n/app_localizations.dart';

// ── Sohbet mesaj modeli (provider'dan bağımsız) ─────────────
part 'ai_chat_widgets.dart';

enum MessageRole { user, model }

class ChatMessage {
  final MessageRole role;
  final String text;
  final DateTime timestamp;

  const ChatMessage({
    required this.role,
    required this.text,
    required this.timestamp,
  });
}


/// Pure helper (unit-tested) — serializes prior turns for single-prompt APIs.
String buildChatPromptWithHistory({
  required List<ChatMessage> prior,
  required String latestUserText,
  int maxMessages = 8,
}) {
  final history = prior.length > maxMessages
      ? prior.sublist(prior.length - maxMessages)
      : prior;
  if (history.isEmpty) return latestUserText;

  final buffer = StringBuffer();
  buffer.writeln('--- conversation ---');
  for (final m in history) {
    final speaker = m.role == MessageRole.user ? 'user' : 'assistant';
    buffer.writeln('$speaker: ${m.text}');
  }
  buffer.writeln('---');
  buffer.write('user: $latestUserText');
  return buffer.toString();
}

const _kSystemPrompt =
    'Sen AetherOS\'un yapay zeka asistanısın. '
    'AetherOS, WASM tabanlı bir mobil otomasyon runtime platformudur. '
    'WASM modülleri, WebAssembly Text (WAT) formatı, workflow JSON tanımları, '
    'görev yönetimi ve otomasyon pipeline\'ları konularında uzman yardım sağla. '
    'Yanıtlarını Türkçe ver. Kod örneklerinde WAT veya JSON formatını kullan.';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _inputCtrl  = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<ChatMessage> _messages = [];

  String? _activeProviderId;
  bool    _loading = false;
  bool    _checked = false;

  @override
  void initState() {
    super.initState();
    _loadActiveProvider();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadActiveProvider() async {
    final id = await AiProviderService.getActiveProviderId();
    if (!mounted) return;
    setState(() {
      _activeProviderId = id;
      _checked = true;
    });
  }

  /// Provider-neutral history window. Rust `aiChat` still takes a single
  /// prompt string; we serialize the last [_kMaxHistoryMessages] turns
  /// until a real multi-message bridge exists.
  static const int _kMaxHistoryMessages = 8;

  String _buildPromptWithHistory(String latestUserText) {
    return buildChatPromptWithHistory(
      prior: _messages,
      latestUserText: latestUserText,
      maxMessages: _kMaxHistoryMessages,
    );
  }

  Future<void> _send([String? quickPrompt]) async {
    final text = (quickPrompt ?? _inputCtrl.text).trim();
    if (text.isEmpty || _loading) return;

    if (_activeProviderId == null) {
      _goToSettings();
      return;
    }

    final promptWithHistory = _buildPromptWithHistory(text);

    final userMsg = ChatMessage(
        role: MessageRole.user, text: text, timestamp: DateTime.now());

    setState(() {
      _messages.add(userMsg);
      _inputCtrl.clear();
      _loading = true;
    });
    _scrollToBottom();

    try {
      final reply = await AiProviderService.chat(
        prompt: promptWithHistory,
        systemPrompt: _kSystemPrompt,
        maxTokens: 2048,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
            role: MessageRole.model, text: reply, timestamp: DateTime.now()));
      });
    } catch (e, st) {
      if (mounted) {
        setState(() {
          _messages.add(ChatMessage(
              role: MessageRole.model,
              text: context.l10n.connectionError(reportError(e, st, where: 'AI sohbeti', l10n: context.l10n)),
              timestamp: DateTime.now()));
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _goToSettings() async {
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const AiSettingsScreen()));
    _loadActiveProvider();
  }

  void _clearChat() {
    setState(() => _messages.clear());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: AppBar(
        backgroundColor: AetherThemeTokens.of(context).canvas,
        title: Row(children: [
          Text(context.l10n.aiAssistant,
              style: TextStyle()),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: (_activeProviderId == null
                      ? AetherStatus.warning
                      : AetherStatus.success)
                  .withOpacity(0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              _activeProviderId == null
                  ? 'Model yok'
                  : aiProviderById(_activeProviderId!).displayName,
              style: TextStyle(
                  color: _activeProviderId == null
                      ? AetherStatus.warning
                      : AetherStatus.success,
                  fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline,
                color: AetherAdaptive.tertiary, size: 20),
            onPressed: _messages.isEmpty ? null : _clearChat,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined,
                color: AetherAdaptive.secondary, size: 20),
            onPressed: _goToSettings,
          ),
        ],
      ),
      body: Column(children: [
        // ── Aktif model uyarısı ──────────────────────
        if (_checked && _activeProviderId == null)
          _ApiKeyWarning(onSetup: _goToSettings),

        // ── Mesaj listesi ───────────────────────────
        Expanded(
          child: _messages.isEmpty
              ? _EmptyChat(onQuickPrompt: _send)
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: _messages.length + (_loading ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == _messages.length) return const _TypingIndicator();
                    final m = _messages[i];
                    return _MessageBubble(
                      message: m,
                      onRunAsAgent: m.role == MessageRole.user
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => AgentScreen(
                                      initialObjective:
                                          objectiveFromChat(m.text)),
                                ),
                              )
                          : null,
                    );
                  },
                ),
        ),

        // ── Girdi alanı ─────────────────────────────
        _InputBar(
          controller: _inputCtrl,
          loading: _loading,
          onSend: () => _send(),
        ),
      ]),
    );
  }
}

// ── API key uyarısı ───────────────────────────────────────

