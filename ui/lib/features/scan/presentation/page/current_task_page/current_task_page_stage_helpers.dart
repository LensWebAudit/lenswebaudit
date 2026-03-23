part of current_task_page;

extension _CurrentTaskPageStageHelpers on _CurrentTaskPageState {
  bool _isTerminalStatus(ScanStatus status) {
    return status == ScanStatus.completed ||
        status == ScanStatus.failed ||
        status == ScanStatus.error ||
        status == ScanStatus.canceled;
  }

  double _statusProgress(String status) {
    switch (status) {
      case 'pending':
        return 0;
      case 'completed':
      case 'skipped':
      case 'failed':
      case 'canceled':
        return 1;
      case 'running':
        return 0.55;
      case 'queued':
        return 0.2;
      case 'initialized':
        return 0.1;
      default:
        return 0;
    }
  }

  Color _statusColor(String status, ColorScheme scheme) {
    switch (status) {
      case 'running':
        return scheme.primary;
      case 'completed':
        return Colors.green;
      case 'skipped':
        return scheme.outlineVariant;
      case 'failed':
        return scheme.error;
      case 'canceled':
        return scheme.outline;
      case 'queued':
        return scheme.secondary;
      case 'initialized':
        return scheme.primary.withValues(alpha: 0.6);
      default:
        return scheme.onSurfaceVariant;
    }
  }

  int _completedStages(
    List<_TaskStage> stages,
    Map<String, _StageState> states,
  ) {
    var count = 0;
    for (final stage in stages) {
      final status = (states[stage.key]?.status ?? '').toLowerCase().trim();
      if (_isStageDone(status)) {
        count += 1;
      }
    }
    return count;
  }

  bool _isStageDone(String status) {
    switch (status) {
      case 'completed':
      case 'skipped':
      case 'failed':
        return true;
      default:
        return false;
    }
  }

  int _stageStatusRank(String status) {
    switch (status) {
      case 'completed':
        return 4;
      case 'failed':
      case 'skipped':
        return 3;
      case 'running':
        return 2;
      case 'queued':
      case 'initialized':
        return 1;
      case 'pending':
        return 0;
      default:
        return -1;
    }
  }
}
