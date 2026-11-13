import 'package:flutter/painting.dart';

/// Açık ve koyu temada okunur kalan, `const` bağlamında kullanılabilen nötr
/// renkler.
///
/// Eski feature ekranları koyu temaya göre `Colors.white70` / `white38`
/// gibi sabitlerle yazılmıştı; açık temada (varsayılan) bunlar görünmez
/// oluyordu. Birincil metin rengi artık hiç verilmeden tema'dan miras
/// alınır; ikincil/üçüncül metin ve çizgiler için bu sabitler kullanılır.
/// Yeni kodda mümkün olduğunda `AetherThemeTokens.of(context)` tercih edilir.
abstract final class AetherAdaptive {
  AetherAdaptive._();

  /// İkincil metin / ikon (≈ `white70`/`white60` yerine).
  static const Color secondary = Color(0xFF737B88);

  /// Üçüncül metin / ipucu / pasif ikon (≈ `white54`/`white38` yerine).
  static const Color tertiary = Color(0xFF8C94A0);

  /// Belirgin ayırıcı / tutamaç (≈ `white24` yerine).
  static const Color hairline = Color(0x3D808080);

  /// İnce kenarlık / hafif dolgu (≈ `white12` yerine).
  static const Color faint = Color(0x1F808080);

  /// Çok hafif dolgu (≈ `white10` yerine).
  static const Color wash = Color(0x1A808080);
}
