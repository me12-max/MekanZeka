import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations_en.dart';
import 'package:mekanzeka_app/l10n/app_localizations_tr.dart';
import 'package:mekanzeka_app/ui/views/agent/agent_panel.dart';

void main() {
  final en = AppLocalizationsEn();
  final tr = AppLocalizationsTr();

  group('localizedIntentRisk', () {
    test('Rust değerleri (Türkçe) arayüz diline çevrilir', () {
      expect(localizedIntentRisk('düşük', en), 'low');
      expect(localizedIntentRisk('orta', en), 'medium');
      expect(localizedIntentRisk('yüksek', en), 'high');
      expect(localizedIntentRisk('kritik', en), 'critical');
      expect(localizedIntentRisk('yüksek', tr), 'yüksek');
    });

    test('İngilizce ham değerler de çevrilir, bilinmeyen değer korunur', () {
      expect(localizedIntentRisk('high', tr), 'yüksek');
      expect(localizedIntentRisk('critical', tr), 'kritik');
      expect(localizedIntentRisk('???', en), '???');
    });
  });

  group('agent paneli metinleri', () {
    test('sekmeler ve durumlar iki dilde de tanımlı', () {
      expect(
        [en.agentTabChat, en.agentTabPlan, en.files, en.agentTabApprovals],
        ['Chat', 'Plan', 'Files', 'Approvals'],
      );
      expect(
        [tr.agentTabChat, tr.agentTabPlan, tr.files, tr.agentTabApprovals],
        ['Sohbet', 'Plan', 'Dosyalar', 'Onay'],
      );
      expect(en.statusIdle, 'Idle');
      expect(tr.statusIdle, 'Beklemede');
      expect(en.statusWaitingApproval, 'Waiting for approval');
      expect(tr.statusWaitingApproval, 'Onay bekliyor');
    });

    test('özet ve ipucu metinleri', () {
      expect(en.intentRiskSummary('high'), 'risk high');
      expect(tr.intentRiskSummary('yüksek'), 'risk yüksek');
      expect(en.intentNeedsClarification, 'needs clarification');
      expect(tr.intentNeedsClarification, 'belirsizlik var');
      expect(en.hideDiff, 'Hide diff');
      expect(tr.hideDiff, "Diff'i gizle");
      expect(en.agentClarificationLabel, 'Clarification');
      expect(tr.agentClarificationLabel, 'Netleştirme');
    });
  });
}
