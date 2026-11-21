import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/commands/built_in_commands.dart';
import 'package:mekanzeka_app/commands/command.dart';
import 'package:mekanzeka_app/core/agent_capabilities.dart';
import 'package:mekanzeka_app/l10n/app_localizations_en.dart';
import 'package:mekanzeka_app/l10n/app_localizations_tr.dart';
import 'package:mekanzeka_app/navigation/navigation_item.dart';
import 'package:mekanzeka_app/state/panel_state.dart';
import 'package:mekanzeka_app/ui/localized_labels.dart';

void main() {
  final tr = AppLocalizationsTr();
  final en = AppLocalizationsEn();

  group('yerleşik komutlar', () {
    test('her komutun başlığı ve açıklaması iki dilde de çözülür', () {
      for (final c in builtInCommands()) {
        final t = localizeCommand(c, tr);
        final e = localizeCommand(c, en);
        expect(t.title.trim(), isNotEmpty, reason: c.id);
        expect(e.title.trim(), isNotEmpty, reason: c.id);
        expect(t.id, c.id);
        expect(t.handler, same(c.handler), reason: 'işleyici korunmalı');
        if (c.description != null) {
          expect(t.description!.trim(), isNotEmpty, reason: c.id);
          expect(e.description!.trim(), isNotEmpty, reason: c.id);
        }
      }
    });

    test('İngilizce kaynaklı komutlar en dilinde özgün başlığı korur', () {
      final byId = {for (final c in builtInCommands()) c.id: c};
      expect(localizeCommand(byId['editor.saveAll']!, en).title, 'Save All');
      expect(localizeCommand(byId['editor.saveAll']!, tr).title, 'Tümünü kaydet');
      expect(localizeCommand(byId['lsp.start']!, en).title, 'Start language servers');
      expect(localizeCommand(byId['lsp.start']!, tr).title, 'Dil sunucularını başlat');
    });

    test('özelleştirilmiş ya da bilinmeyen başlık olduğu gibi kalır', () {
      final custom = Command(
        id: 'editor.closeTab',
        title: 'Sekmeyi kapat',
        category: 'File',
        handler: (_) async {},
      );
      final l = localizeCommand(custom, tr);
      expect(l.title, 'Sekmeyi kapat');
      expect(l.category, 'File');

      final unknown = Command(id: 'x.y', title: 'Özel', handler: (_) async {});
      expect(localizeCommand(unknown, en).title, 'Özel');
    });

    test('kategoriler yerelleşir', () {
      final c = Command(
          id: 'x', title: 't', category: 'View', handler: (_) async {});
      expect(localizeCommand(c, tr).category, 'Görünüm');
      expect(localizeCommand(c, en).category, 'View');
    });
  });

  group('yetki kataloğu', () {
    test('Türkçe çeviri katalogdaki özgün metinle birebir aynıdır', () {
      for (final c in kAgentCapabilities) {
        expect(localizedCapabilityLabel(c, tr), c.label, reason: c.id);
        expect(localizedCapabilityDescription(c, tr), c.description,
            reason: c.id);
        expect(localizedCapabilityLabel(c, en).trim(), isNotEmpty);
        expect(localizedCapabilityDescription(c, en).trim(), isNotEmpty);
      }
    });

    test('özet iki dilde üretilir', () {
      final ids = ['task_execution', 'log_read'];
      expect(localizedCapabilitySummary(ids, tr), capabilitySummary(ids));
      expect(localizedCapabilitySummary(ids, en), 'Task queue, Log reading');
      expect(localizedCapabilitySummary(const [], tr), 'Yetki yok');
      expect(localizedCapabilitySummary(const [], en), 'No permissions');
    });

    test('bilinmeyen kimlik olduğu gibi döner', () {
      expect(localizedCapabilityLabelById('yok_boyle_bir_sey', en),
          'yok_boyle_bir_sey');
    });
  });

  group('etkinlik ve panel etiketleri', () {
    test('yerleşik etkinlik çevrilir, özel olan korunur', () {
      const explorer = NavigationItem(
          id: BuiltInActivities.explorer,
          title: 'Explorer',
          icon: IconData(0xe000));
      expect(localizedActivityTitle(explorer, en), en.navExplorer);
      const custom = NavigationItem(
          id: 'ozel', title: 'Benim sekmem', icon: IconData(0xe000));
      expect(localizedActivityTitle(custom, tr), 'Benim sekmem');
    });

    test('panel sekmeleri çevrilir, bilinmeyen korunur', () {
      expect(
          localizedPanelLabel(
              const PanelViewState(id: 'problems', label: 'Problems'), tr),
          'Sorunlar');
      expect(
          localizedPanelLabel(
              const PanelViewState(id: 'problems', label: 'Problems'), en),
          'Problems');
      expect(
          localizedPanelLabel(
              const PanelViewState(id: 'ozel', label: 'Benim'), tr),
          'Benim');
    });
  });
}
