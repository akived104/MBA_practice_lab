import 'package:flutter/widgets.dart';

import '../data/app_store.dart';

/// Makes the [AppStore] available to the widget tree and rebuilds
/// dependants when it notifies.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
      : super(notifier: store);

  static AppStore watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static AppStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  AppStore get store => StoreScope.watch(this);
  AppStore get storeRead => StoreScope.read(this);
}
