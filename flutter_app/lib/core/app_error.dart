import 'dart:async';

import '../l10n/app_localizations.dart';
import 'app_log.dart';

sealed class AetherAppException implements Exception {
  final String message;
  final Object? cause;
  const AetherAppException(this.message, [this.cause]);
  @override
  String toString() => message;
}

final class AetherNetworkException extends AetherAppException {
  const AetherNetworkException(super.message, [super.cause]);
}

final class AetherValidationException extends AetherAppException {
  const AetherValidationException(super.message, [super.cause]);
}

final class AetherBackendException extends AetherAppException {
  const AetherBackendException(super.message, [super.cause]);
}

/// Maps exceptions to a short user-visible string.
///
/// Pass [l10n] from UI (`context.l10n`) when available so messages follow locale.
String userFacingError(Object error, [AppLocalizations? l10n]) {
  if (error is AetherAppException) return error.message;
  if (error is TimeoutException) {
    return l10n?.errorTimeout ??
        'İşlem zaman aşımına uğradı. Lütfen tekrar dene.';
  }
  if (error is FormatException) {
    return l10n?.errorBadFormat ?? 'Sunucudan beklenmeyen veri alındı.';
  }
  final raw = error.toString().replaceFirst('Exception: ', '').trim();
  if (raw.isEmpty) {
    return l10n?.errorGeneric ?? 'Beklenmeyen bir hata oluştu.';
  }
  final lower = raw.toLowerCase();
  if (lower.contains('permission denied') &&
      (lower.contains('os error 13') || lower.contains('spawn'))) {
    return l10n?.errorPermissionSpawn ??
        'Bu cihazda harici program çalıştırılamıyor (izin yok). '
            'Android bu tür işlemleri kısıtlıyor olabilir.';
  }
  return raw.length > 240 ? '${raw.substring(0, 237)}...' : raw;
}

/// [userFacingError] + günlüğe kayıt. Kullanıcıya kısa bir metin gösterilirken
/// ayrıntı (istisna + yığın) `AppLog`'a (dolayısıyla Sentry'ye) gider; böylece
/// ekranda görünen hata sahada da izlenebilir.
///
/// [where] hatanın hangi işlemde oluştuğunu söyler (ör. 'Hızlı aç').
String reportError(
  Object error,
  StackTrace? stack, {
  required String where,
  AppLocalizations? l10n,
}) {
  AppLog.warn('$where başarısız', error, stack);
  return userFacingError(error, l10n);
}
