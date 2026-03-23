import 'package:flutter/widgets.dart';

class AppNavScope extends InheritedWidget {
  const AppNavScope({
    super.key,
    required this.setPage,
    required super.child,
  });

  final void Function(String key) setPage;

  static AppNavScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppNavScope>();
    assert(scope != null, 'AppNavScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppNavScope oldWidget) => false;
}
