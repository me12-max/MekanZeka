import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/features/terminal/domain/terminal_format.dart';

void main() {
  test('parseVerdict bilinen değerleri çözer, bilinmeyeni deny sayar', () {
    expect(parseVerdict('allow'), TerminalVerdict.allow);
    expect(parseVerdict('ask'), TerminalVerdict.ask);
    expect(parseVerdict('deny'), TerminalVerdict.deny);
    expect(parseVerdict('???'), TerminalVerdict.deny);
    expect(parseVerdict(''), TerminalVerdict.deny);
  });

  test('canOfferShell yalnız masaüstü + PTY + embedded değilken true', () {
    bool f(bool d, bool e, bool p) =>
        canOfferShell(isDesktop: d, isEmbedded: e, pty: p);
    expect(f(true, false, true), isTrue);
    expect(f(false, false, true), isFalse); // mobil
    expect(f(true, true, true), isFalse); // embedded
    expect(f(true, false, false), isFalse); // PTY yok
  });

  test('limitLines kısa çıktıya dokunmaz, uzunu kırpar', () {
    expect(limitLines('a\nb', maxLines: 5), 'a\nb');
    final long = List.generate(10, (i) => 'l$i').join('\n');
    final cut = limitLines(long, maxLines: 3);
    expect(cut, 'l0\nl1\nl2\n(… 7 satır daha)');
  });

  test('hızlı komutlar boş değil ve boşluk içermez', () {
    expect(kQuickCommands, isNotEmpty);
    for (final c in kQuickCommands) {
      expect(c.contains(' '), isFalse);
    }
  });
}
