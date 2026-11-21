import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/commands/command.dart';
import 'package:mekanzeka_app/commands/command_search.dart';

Command c(String id, String title, {String cat = 'General', String? desc}) =>
    Command(id: id, title: title, category: cat, description: desc, handler: (_) async {});

void main() {
  final all = [
    c('a.save', 'Save File', cat: 'File'),
    c('a.saveAll', 'Save All Files', cat: 'File'),
    c('b.toggle', 'Toggle Sidebar', cat: 'View'),
    c('b.word', 'Toggle Word Wrap', cat: 'View'),
    c('c.git', 'Open Source Control', cat: 'Git', desc: 'commit and diff'),
  ];

  test('boş sorgu: son kullanılanlar önce, sonra kategori/başlık', () {
    final r = rankCommands(all, '', recents: ['b.word', 'a.save']);
    expect(r.take(2).map((e) => e.id), ['b.word', 'a.save']);
    expect(r.length, all.length);
  });

  test('önek, kelime başı ve alt dizeden önce gelir', () {
    final r = rankCommands(all, 'sa');
    expect(r.first.id, 'a.save'); // önek, kısa olan
    expect(r.map((e) => e.id), contains('a.saveAll'));
  });

  test('kelime başı eşleşmesi', () {
    final r = rankCommands(all, 'wrap');
    expect(r.single.id, 'b.word');
  });

  test('harf dizisi (subsequence) eşleşir', () {
    final r = rankCommands(all, 'tsb');
    expect(r.single.id, 'b.toggle');
  });

  test('kategori, kimlik ve açıklama düşük puanla bulunur', () {
    expect(rankCommands(all, 'git').single.id, 'c.git');
    expect(rankCommands(all, 'commit').single.id, 'c.git');
    expect(rankCommands(all, 'b.word').single.id, 'b.word');
  });

  test('eşleşmeyen elenir; eşit puanda son kullanılan öne geçer', () {
    expect(rankCommands(all, 'zzzz'), isEmpty);
    final r = rankCommands(all, 'toggle', recents: ['b.word']);
    expect(r.first.id, 'b.word');
  });
}
