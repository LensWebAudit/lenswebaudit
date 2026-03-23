library current_task_page;

import 'package:flutter/material.dart';

import '../../../../core/domain/entity/system_models.dart';
import '../../../../core/domain/router/app_routes.dart';
import '../../../../core/presentation/page/app_shell.dart';
import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../logs/domain/entity/log_models.dart';
import '../../domain/entity/scan_models.dart';

part 'current_task_page/current_task_page_format_helpers.dart';
part 'current_task_page/current_task_page_models.dart';
part 'current_task_page/current_task_page_stage_helpers.dart';
part 'current_task_page/current_task_page_state_helpers.dart';
part 'current_task_page/current_task_page_stages_section.dart';
part 'current_task_page/current_task_page_summary_section.dart';
part 'current_task_page/current_task_page_timeline_section.dart';

class CurrentTaskPage extends StatefulWidget {
  const CurrentTaskPage({super.key});

  @override
  State<CurrentTaskPage> createState() => _CurrentTaskPageState();
}

class _CurrentTaskPageState extends State<CurrentTaskPage> {
  bool _showAllEvents = false;
  bool _showStages = true;
  _CurrentTaskView _view = _CurrentTaskView.overview;

  void _updateView(VoidCallback update) {
    setState(update);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final record = _currentRecord(state);

    if (record == null && state.scanId.isEmpty && state.history.isEmpty) {
      return _emptyState(context);
    }

    final scanId = record?.id ?? state.scanId;
    final target = record?.url.isNotEmpty == true ? record!.url : state.scanUrl;
    final status = record?.status ?? state.scanStatus;
    final events = _filteredEvents(state, scanId);
    final stages = _scanStages();
    final stageStates = _buildStageStates(events);
    final completedStages = _completedStages(stages, stageStates);
    final progress = _progressFromStages(stages, stageStates);
    final startedAt = _startedAt(record, state.currentJob);
    final terminal = _isTerminalStatus(status);
    final endedAt = terminal ? _endedAt(record, state.currentJob) : null;
    final elapsed = _elapsedDuration(startedAt, endedAt, terminal);
    final averageDuration = _averageDuration(state.history);
    final eta = terminal
        ? Duration.zero
        : _estimateEta(elapsed, progress, averageDuration, state.scanConfig);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;

        return Column(
          children: [
            _summaryCard(
              context,
              scanId: scanId,
              target: target,
              status: status,
              progress: progress,
              elapsed: elapsed,
              eta: eta,
              currentStage: _currentStageTitle(events),
              view: _view,
              completedStages: completedStages,
              totalStages: stages.length,
              eventCount: events.length,
            ),
            const SizedBox(height: 16),
            if (_view == _CurrentTaskView.overview) ...[
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 8,
                      child: _processCard(context, stages, stageStates),
                    ),
                    const SizedBox(width: 16),
                    Expanded(flex: 4, child: _infraCard(context, state)),
                  ],
                )
              else
                Column(
                  children: [
                    _processCard(context, stages, stageStates),
                    const SizedBox(height: 16),
                    _infraCard(context, state),
                  ],
                ),
              const SizedBox(height: 16),
              _timelineCard(context, events),
            ] else if (_view == _CurrentTaskView.stages) ...[
              _processCard(context, stages, stageStates),
              const SizedBox(height: 16),
              _infraCard(context, state),
            ] else ...[
              _timelineCard(context, events, forceAll: true),
              const SizedBox(height: 16),
              _infraCard(context, state),
            ],
          ],
        );
      },
    );
  }
}
