part of current_task_page;

class _TaskStage {
  const _TaskStage(this.key, this.title, this.weight, {this.hint});

  final String key;
  final String title;
  final double weight;
  final String? hint;
}

class _StageState {
  const _StageState({
    required this.status,
    required this.detail,
  });

  final String status;
  final String detail;
}

enum _CurrentTaskView {
  overview,
  stages,
  events,
}
