import 'package:flutter/material.dart';

import '../../domain/router/app_routes.dart';
import '../../../features/dashboard/presentation/page/dashboard_page.dart';
import '../../../features/help/presentation/page/help_page.dart';
import '../../../features/logs/presentation/page/logs_page.dart';
import '../../../features/reports/presentation/page/reports_page.dart';
import '../../../features/scan/domain/entity/scan_models.dart';
import '../../../features/scan/presentation/page/current_task_page.dart';
import '../../../features/scan/presentation/page/new_scan_page.dart';
import '../../../features/settings/presentation/page/settings_page.dart';
import '../view_model/app_state.dart';
import '../widget/common.dart';
import 'app_shell/app_nav_scope.dart';
import 'app_shell/app_shell_nav_item.dart';
import 'app_shell/app_shell_sidebar.dart';
import 'app_shell/app_shell_topbar.dart';

export 'app_shell/app_nav_scope.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _state = AppState();
  String _page = AppRoutes.dashboard;
  bool _pinCurrentScanPage = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _boot();
    });
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await _state.loadScanProfiles();
    await _state.ensureServerReady();
    await _state.loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isDesktop = platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux ||
        platform == TargetPlatform.macOS;

    return AppNavScope(
      setPage: _setPage,
      child: AppStateScope(
        state: _state,
        child: AnimatedBuilder(
          animation: _state,
          builder: (context, _) {
            final compact =
                !isDesktop && MediaQuery.of(context).size.width < 1100;
            final hasActiveScan = _hasActiveScan();
            final items = buildAppShellNavItems(hasActiveScan: hasActiveScan);
            final currentItem = items.firstWhere(
              (item) => item.key == _page,
              orElse: () => items.first,
            );
            final queuedCount = _countByStatus(ScanStatus.queued);
            final runningCount = _countByStatus(ScanStatus.running);

            return Scaffold(
              backgroundColor: Colors.transparent,
              drawer: compact
                  ? Drawer(
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      child: AppShellSidebar(
                        page: _page,
                        items: items,
                        queuedCount: queuedCount,
                        runningCount: runningCount,
                        serverStatusLabel:
                            appShellServerStatusLabel(_state.serverStatus),
                        wsConnected: _state.wsConnected,
                        onSelect: _setPage,
                      ),
                    )
                  : null,
              body: ColoredBox(
                color: const Color(0xFFF6F7FB),
                child: SafeArea(
                  child: PageContainer(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: compact
                          ? _CompactShellLayout(
                              topbar: AppShellTopbar(
                                item: currentItem,
                                hasActiveScan: hasActiveScan,
                                showMenu: true,
                                onOpenScan: () => _setPage(AppRoutes.scan),
                              ),
                              body: _pageBody(hasActiveScan),
                            )
                          : _WideShellLayout(
                              sidebar: AppShellSidebar(
                                page: _page,
                                items: items,
                                queuedCount: queuedCount,
                                runningCount: runningCount,
                                serverStatusLabel: appShellServerStatusLabel(
                                    _state.serverStatus),
                                wsConnected: _state.wsConnected,
                                onSelect: _setPage,
                              ),
                              topbar: AppShellTopbar(
                                item: currentItem,
                                hasActiveScan: hasActiveScan,
                                onOpenScan: () => _setPage(AppRoutes.scan),
                              ),
                              body: _pageBody(hasActiveScan),
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pageBody(bool hasActiveScan) {
    switch (_page) {
      case AppRoutes.dashboard:
        return const DashboardPage();
      case AppRoutes.scan:
        final showCurrentScan =
            hasActiveScan || (_pinCurrentScanPage && _hasScanContext());
        return showCurrentScan ? const CurrentTaskPage() : const NewScanPage();
      case AppRoutes.reports:
        return const ReportsPage();
      case AppRoutes.logs:
        return const LogsPage();
      case AppRoutes.settings:
        return const SettingsPage();
      case AppRoutes.help:
        return const HelpPage();
      default:
        return const DashboardPage();
    }
  }

  void _setPage(String key) {
    setState(() {
      _page = key;
      if (key == AppRoutes.scan) {
        _pinCurrentScanPage = _hasActiveScan();
      }
    });
  }

  int _countByStatus(ScanStatus status) {
    return _state.history.where((record) => record.status == status).length;
  }

  bool _hasActiveScan() {
    final status = _state.scanStatus;
    if (status == ScanStatus.running || status == ScanStatus.queued) {
      return true;
    }
    if (_state.scanId.isNotEmpty &&
        (status == ScanStatus.completed ||
            status == ScanStatus.failed ||
            status == ScanStatus.error ||
            status == ScanStatus.canceled)) {
      return false;
    }
    return _state.history.any(
      (record) =>
          record.status == ScanStatus.running ||
          record.status == ScanStatus.queued,
    );
  }

  bool _hasScanContext() {
    return _state.scanId.isNotEmpty || _state.currentJob != null;
  }
}

class _WideShellLayout extends StatelessWidget {
  const _WideShellLayout({
    required this.sidebar,
    required this.topbar,
    required this.body,
  });

  static const double _sidebarWidth = 280;

  final Widget sidebar;
  final Widget topbar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _sidebarWidth,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(child: sidebar),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    topbar,
                    const SizedBox(height: 18),
                    body,
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CompactShellLayout extends StatelessWidget {
  const _CompactShellLayout({
    required this.topbar,
    required this.body,
  });

  final Widget topbar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          topbar,
          const SizedBox(height: 18),
          body,
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
