// ============================================================
// flutter_app/lib/core/agent_capability_selection.dart
//
// Agent panelinde işaretlenen yetkilerin (Terminal, GitHub, …) panel
// kapanıp açılsa da KORUNMASI için paylaşılan seçim.
//
// Neden: seçim `AgentPanel`'in State'inde tutuluyordu. Mobilde panel
// kapatılıp (denetim/Explorer'a bakmak için) yeniden açılınca State yeniden
// kuruluyor ve yetkiler varsayılana dönüyordu → "GitHub" kutusu kendiliğinden
// kapanıyor, sonraki mesajlarda gh_* araçları agent'a hiç sunulmuyordu.
//
// Yalnızca bellekte tutulur: uygulama yeniden başlayınca hassas yetkiler
// (GitHub, silme…) varsayılana, yani kapalıya döner.
// ============================================================

import 'agent_capabilities.dart';

class AgentCapabilitySelection {
  AgentCapabilitySelection._();

  static final Set<String> _shared = {...kDefaultWorkbenchCapabilities};

  /// Paylaşılan, DEĞİŞTİRİLEBİLİR küme (panel doğrudan bunu günceller).
  static Set<String> get shared => _shared;

  /// Varsayılana döndür (testler / "sıfırla" için).
  static void reset() {
    _shared
      ..clear()
      ..addAll(kDefaultWorkbenchCapabilities);
  }
}
