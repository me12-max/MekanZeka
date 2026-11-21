import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/application/services/agent_audit_format.dart';
import 'package:mekanzeka_app/core/agent_context.dart';
import 'package:mekanzeka_app/state/agent_state.dart';

AgentMessageState _m(String id, String role, String content) =>
    AgentMessageState(id: id, role: role, content: content);

void main() {
  group('buildConversationContext', () {
    test('boş konuşmada boş döner', () {
      expect(buildConversationContext(const []), '');
      expect(buildConversationContext([_m('x', 'system', 'bilgi')]), '');
    });

    test('etiketler ve tek satıra indirme', () {
      final ctx = buildConversationContext([
        _m('u1', 'user', 'run durumuna\n bak'),
        _m('done-1', 'system', 'Tamamlandı'),
        _m('err-1', 'system', 'hata oldu'),
        _m('other', 'system', 'yok sayılır'),
      ]);
      expect(ctx.startsWith(kConversationContextMarker), isTrue);
      expect(ctx, contains('Kullanıcı: run durumuna bak'));
      expect(ctx, contains('Agent: Tamamlandı'));
      expect(ctx, contains('Hata: hata oldu'));
      expect(ctx, isNot(contains('yok sayılır')));
    });

    test('son N mesaj ve mesaj başı kırpma', () {
      final msgs = [
        for (var i = 0; i < 10; i++) _m('u$i', 'user', 'mesaj$i'),
      ];
      final ctx = buildConversationContext(msgs, maxMessages: 3);
      expect(ctx, isNot(contains('mesaj6')));
      expect(ctx, contains('mesaj7'));
      expect(ctx, contains('mesaj9'));

      final long = buildConversationContext(
        [_m('u', 'user', 'a' * 900)],
        perMessage: 50,
      );
      expect(long, contains('${'a' * 50}…'));
    });

    test('toplam sınır eskileri atar', () {
      final msgs = [
        for (var i = 0; i < 6; i++) _m('u$i', 'user', 'k$i ${'x' * 300}'),
      ];
      final ctx = buildConversationContext(msgs, totalChars: 700);
      expect(ctx, contains('k5'));
      expect(ctx, isNot(contains('k0')));
    });
  });

  group('GitHub notu', () {
    test('bağlı değilken boş, bağlıyken repo ve araçları içerir', () {
      expect(buildGithubHint(null), '');
      expect(buildGithubHint('  '), '');
      final h = buildGithubHint('aet2026/Teyptest');
      expect(h, contains('aet2026/Teyptest'));
      expect(h, contains('gh_file_get'));
      expect(h, contains('gh_file_push'));
      expect(appendGithubHint('x', ''), 'x');
    });

    test('parseObjective not ve bağlamı kullanıcı metninden ayıklar', () {
      final ctx = buildConversationContext([_m('u1', 'user', 'önce')]);
      final obj = appendConversationContext(
        appendGithubHint('düzelt', buildGithubHint('a/b')),
        ctx,
      );
      final parsed = parseObjective(obj);
      expect(parsed.text, 'düzelt');
      expect(parsed.attachments, isEmpty);
    });
  });

  group('appendConversationContext + parseObjective', () {
    test('boş bağlam objective\'i değiştirmez', () {
      expect(appendConversationContext('merhaba', ''), 'merhaba');
    });

    test('bağlam başlığı ve eklerden temizlenir', () {
      final ctx = buildConversationContext([
        _m('u1', 'user', 'önceki istek'),
        _m('done-1', 'system', 'bitti'),
      ]);
      final obj = appendConversationContext('durumuna tekrar bak', ctx);
      expect(obj, contains('önceki istek'));
      final parsed = parseObjective(obj);
      expect(parsed.text, 'durumuna tekrar bak');
      expect(parsed.attachments, isEmpty);
    });
  });
}
