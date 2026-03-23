part of app_state;

class AppStateScope extends StatefulWidget {
  const AppStateScope({
    super.key,
    required this.state,
    required this.child,
  });

  final AppState state;
  final Widget child;

  static AppState of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_InheritedAppState>();
    assert(scope != null, 'AppStateScope is missing in widget tree');
    return scope!.state;
  }

  @override
  State<AppStateScope> createState() => _AppStateScopeState();
}

class _AppStateScopeState extends State<AppStateScope> {
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onChange);
  }

  @override
  void didUpdateWidget(covariant AppStateScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      oldWidget.state.removeListener(_onChange);
      widget.state.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    setState(() => _tick++);
  }

  @override
  Widget build(BuildContext context) {
    return _InheritedAppState(
      tick: _tick,
      state: widget.state,
      child: widget.child,
    );
  }
}

class _InheritedAppState extends InheritedWidget {
  const _InheritedAppState({
    required this.tick,
    required this.state,
    required super.child,
  });

  final int tick;
  final AppState state;

  @override
  bool updateShouldNotify(_InheritedAppState oldWidget) {
    return oldWidget.tick != tick;
  }
}
