import 'package:flutter/widgets.dart';

import 'services/service_locator.dart';

/// Provides [ServiceLocator] to the widget tree (Workbench + legacy screens).
///
/// Installed once in [MekanZekaApp]. Feature screens read services via
/// [ServiceScope.of] instead of importing [MekanApi].
class ServiceScope extends InheritedWidget {
  const ServiceScope({
    super.key,
    required this.services,
    required super.child,
  });

  final ServiceLocator services;

  static ServiceLocator of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ServiceScope>();
    assert(scope != null, 'ServiceScope not found — wrap app with ServiceScope');
    return scope!.services;
  }

  /// Abonelik kaydetmeden okur. `initState` gibi `dependOn…` çağrısının
  /// yasak olduğu yerlerde (debug'da "called before initState() completed"
  /// hatası verir; release'te kontrol kalktığı için fark edilmez) kullanın.
  /// Servis kümesi uygulama ömrü boyunca değişmediğinden abonelik gerekmez.
  static ServiceLocator read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ServiceScope>();
    assert(scope != null, 'ServiceScope not found — wrap app with ServiceScope');
    return scope!.services;
  }

  static ServiceLocator? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<ServiceScope>()?.services;
  }

  @override
  bool updateShouldNotify(ServiceScope oldWidget) =>
      services != oldWidget.services;
}
