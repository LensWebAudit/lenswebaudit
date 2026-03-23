import 'package:flutter/material.dart';

import '../../../../core/domain/router/app_routes.dart';
import '../../../../core/presentation/page/app_shell.dart';
import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../scan/domain/entity/scan_models.dart';

class TargetsPage extends StatefulWidget {
  const TargetsPage({super.key});

  @override
  State<TargetsPage> createState() => _TargetsPageState();
}

class _TargetsPageState extends State<TargetsPage> {
  String _query = '';
  String _status = 'all';

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final targets = _buildTargets(state.history);

    final filtered = targets.where((target) {
      final matchesQuery = _query.trim().isEmpty ||
          target.url.toLowerCase().contains(_query.trim().toLowerCase());
      final matchesStatus =
          _status == 'all' || target.status.name.trim() == _status;
      return matchesQuery && matchesStatus;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        return Column(
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _targetsCard(context, state, filtered)),
                  const SizedBox(width: 16),
                  SizedBox(width: 320, child: _sideInfo(context)),
                ],
              )
            else
              Column(
                children: [
                  _targetsCard(context, state, filtered),
                  const SizedBox(height: 16),
                  _sideInfo(context),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _targetsCard(
    BuildContext context,
    AppState state,
    List<_TargetEntry> targets,
  ) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Каталог целей',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Список уникальных URL из истории запусков для быстрого повторного запуска.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Поиск цели...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  initialValue: _status,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Все статусы')),
                    DropdownMenuItem(
                      value: 'completed',
                      child: Text('Готово'),
                    ),
                    DropdownMenuItem(
                      value: 'running',
                      child: Text('В работе'),
                    ),
                    DropdownMenuItem(
                      value: 'queued',
                      child: Text('В очереди'),
                    ),
                    DropdownMenuItem(value: 'failed', child: Text('Ошибка')),
                    DropdownMenuItem(
                      value: 'error',
                      child: Text('Ошибка (API)'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _status = value ?? 'all'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (targets.isEmpty)
            const Text(
              'Пока нет данных о целях. Запустите сканирование, чтобы заполнить каталог.',
            )
          else
            Column(
              children: targets
                  .map((target) => _targetRow(context, state, target))
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _targetRow(BuildContext context, AppState state, _TargetEntry target) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.center_focus_strong),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target.url,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  Text(
                    'Запусков: ${target.count} • ${_formatDate(target.lastStarted)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pill(
              background: _statusColor(context, target.status),
              child: Text(_statusLabel(target.status)),
            ),
            const SizedBox(width: 8),
            GhostButton(
              onPressed: () {
                state.setDraftUrl(target.url);
                AppNavScope.of(context).setPage(AppRoutes.scan);
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Проверить'),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_outward, size: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sideInfo(BuildContext context) {
    return Column(
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Советы',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Каталог строится по истории запусков. Для чистого demo-flow можно заранее прогнать эталонные цели и затем быстро возвращаться к ним из этого списка.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SoftCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Фильтры',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Используйте поиск и фильтр по статусу, чтобы быстро найти нужный сервис перед повторной проверкой.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<_TargetEntry> _buildTargets(List<ScanRecord> history) {
    final entries = <String, _TargetEntry>{};
    for (final record in history) {
      final url = record.url.trim();
      if (url.isEmpty) {
        continue;
      }

      final existing = entries[url];
      if (existing == null) {
        entries[url] = _TargetEntry(
          url: url,
          count: 1,
          status: record.status,
          lastStarted: record.startedAt,
        );
        continue;
      }

      final useCurrent = record.startedAt.isAfter(existing.lastStarted);
      entries[url] = existing.copyWith(
        count: existing.count + 1,
        status: useCurrent ? record.status : existing.status,
        lastStarted: useCurrent ? record.startedAt : existing.lastStarted,
      );
    }

    final list = entries.values.toList();
    list.sort((left, right) => right.lastStarted.compareTo(left.lastStarted));
    return list;
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _statusLabel(ScanStatus status) {
    switch (status) {
      case ScanStatus.completed:
        return 'Готово';
      case ScanStatus.running:
        return 'В работе';
      case ScanStatus.queued:
        return 'В очереди';
      case ScanStatus.failed:
      case ScanStatus.error:
        return 'Ошибка';
      case ScanStatus.canceled:
        return 'Остановлено';
      case ScanStatus.idle:
        return 'Ожидание';
    }
  }

  Color _statusColor(BuildContext context, ScanStatus status) {
    switch (status) {
      case ScanStatus.completed:
        return const Color(0x3322C55E);
      case ScanStatus.running:
        return const Color(0x3338BDF8);
      case ScanStatus.queued:
        return const Color(0x33F59E0B);
      case ScanStatus.failed:
      case ScanStatus.error:
        return const Color(0x33F43F5E);
      case ScanStatus.canceled:
        return const Color(0x33868E96);
      case ScanStatus.idle:
        return Theme.of(context).colorScheme.surfaceContainerHighest;
    }
  }
}

class _TargetEntry {
  const _TargetEntry({
    required this.url,
    required this.count,
    required this.status,
    required this.lastStarted,
  });

  final String url;
  final int count;
  final ScanStatus status;
  final DateTime lastStarted;

  _TargetEntry copyWith({
    String? url,
    int? count,
    ScanStatus? status,
    DateTime? lastStarted,
  }) {
    return _TargetEntry(
      url: url ?? this.url,
      count: count ?? this.count,
      status: status ?? this.status,
      lastStarted: lastStarted ?? this.lastStarted,
    );
  }
}
