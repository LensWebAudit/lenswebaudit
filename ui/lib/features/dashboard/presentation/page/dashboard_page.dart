library dashboard_page;

import 'package:flutter/material.dart';

import '../../../../core/domain/router/app_routes.dart';
import '../../../../core/presentation/page/app_shell.dart';
import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../logs/domain/entity/log_models.dart';
import '../../../scan/domain/entity/scan_models.dart';

part 'dashboard_page/dashboard_page_helpers.dart';
part 'dashboard_page/dashboard_page_recent_section.dart';
part 'dashboard_page/dashboard_page_summary_section.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final stats = _buildStats(state);
    final recent = state.history.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heroCard(context, stats),
        const SizedBox(height: 16),
        _recentScans(context, recent),
      ],
    );
  }
}
