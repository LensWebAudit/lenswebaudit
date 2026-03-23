library new_scan_page;

import 'package:flutter/material.dart';

import '../../../../core/domain/router/app_routes.dart';
import '../../../../core/domain/validation/url_validator.dart';
import '../../../../core/presentation/page/app_shell.dart';
import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../logs/domain/entity/log_models.dart';
import '../../domain/entity/scan_models.dart';
import '../../domain/service/scan_config_advisor.dart';
import '../../../settings/domain/entity/settings_profile_models.dart';
import 'current_task_page.dart';

part 'new_scan_page/new_scan_page_activity_section.dart';
part 'new_scan_page/new_scan_page_logic_helpers.dart';
part 'new_scan_page/new_scan_page_models.dart';
part 'new_scan_page/new_scan_page_target_profile_section.dart';
part 'new_scan_page/new_scan_page_launch_section.dart';
part 'new_scan_page/new_scan_page_wizard_section.dart';

class NewScanPage extends StatefulWidget {
  const NewScanPage({super.key});

  @override
  State<NewScanPage> createState() => _NewScanPageState();
}

class _NewScanPageState extends State<NewScanPage> {
  final _url = TextEditingController();

  int _step = 1;
  String _profile = 'standard';
  bool _bound = false;
  bool _profilePickedManually = false;

  void _updateView(VoidCallback update) {
    setState(update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bound) {
      return;
    }
    final state = AppStateScope.of(context);
    _url.text = state.draftUrl.isNotEmpty
        ? state.draftUrl
        : (state.scanUrl.isNotEmpty ? state.scanUrl : 'https://example.com');
    _bound = true;
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final hasActiveScan = state.scanStatus == ScanStatus.running ||
        state.scanStatus == ScanStatus.queued ||
        state.history.any(
          (record) =>
              record.status == ScanStatus.running ||
              record.status == ScanStatus.queued,
        );

    if (hasActiveScan) {
      return const CurrentTaskPage();
    }

    return Column(
      children: [
        _wizardCard(state),
      ],
    );
  }
}
