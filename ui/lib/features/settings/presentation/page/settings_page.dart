import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../scan/domain/entity/scan_models.dart';
import '../../../scan/domain/service/scan_config_advisor.dart';
import '../../domain/entity/settings_profile_models.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  ScanConfig _cfg = ScanConfig.defaults();

  final TextEditingController _search = TextEditingController();
  final TextEditingController _bindingTarget = TextEditingController();
  final TextEditingController _maxDepth = TextEditingController();
  final TextEditingController _maxPages = TextEditingController();
  final TextEditingController _timeoutSec = TextEditingController();
  final TextEditingController _maxResponseBytes = TextEditingController();
  final TextEditingController _userAgent = TextEditingController();
  final TextEditingController _excludePrefixes = TextEditingController();
  final TextEditingController _maxDirsToCheck = TextEditingController();
  final TextEditingController _maxFilesToCheck = TextEditingController();

  final TextEditingController _activeMaxRequests = TextEditingController();
  final TextEditingController _activeRateLimitMs = TextEditingController();
  final TextEditingController _activeMaxFormTests = TextEditingController();
  final TextEditingController _activeMaxParamTests = TextEditingController();
  final TextEditingController _activePaths = TextEditingController();
  final TextEditingController _activeSqlPayloads = TextEditingController();

  bool _boundToState = false;
  String? _selectedProfileId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_boundToState) return;
    final state = AppStateScope.of(context);
    _cfg = state.scanConfig;
    _applyToControllers(_cfg);
    _boundToState = true;
  }

  @override
  void dispose() {
    _search.dispose();
    _bindingTarget.dispose();
    _maxDepth.dispose();
    _maxPages.dispose();
    _timeoutSec.dispose();
    _maxResponseBytes.dispose();
    _userAgent.dispose();
    _excludePrefixes.dispose();
    _maxDirsToCheck.dispose();
    _maxFilesToCheck.dispose();
    _activeMaxRequests.dispose();
    _activeRateLimitMs.dispose();
    _activeMaxFormTests.dispose();
    _activeMaxParamTests.dispose();
    _activePaths.dispose();
    _activeSqlPayloads.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final preview = _previewConfig();
    final validation = _buildValidation(preview);
    final forecast = scanConfigForecast(preview);
    final diff = scanConfigDiff(preview);
    final showPassive = _hasPassiveMatches();
    final showActive = _hasActiveMatches();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1080;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbarCard(state, preview, validation, forecast, diff),
            const SizedBox(height: 16),
            if (!showPassive && !showActive)
              _emptySearchState()
            else if (wide && showPassive && showActive)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _passiveSection(validation)),
                  const SizedBox(width: 16),
                  Expanded(child: _activeSection(validation)),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showPassive) _passiveSection(validation),
                  if (showPassive && showActive) const SizedBox(height: 16),
                  if (showActive) _activeSection(validation),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _toolbarCard(
    AppState state,
    ScanConfig preview,
    _SettingsValidation validation,
    ScanConfigForecast forecast,
    List<ScanConfigDiffItem> diff,
  ) {
    final hasQuery = _search.text.trim().isNotEmpty;
    final selectedProfile = _selectedProfile(state);
    final warnings = <String>{
      ...validation.warnings,
      ...forecast.warnings,
    }.toList();

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              labelText: 'Поиск по настройкам',
              suffixIcon: hasQuery
                  ? IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          UniformWrapGrid(
            minItemWidth: 180,
            maxColumns: 3,
            children: [
              GhostButton(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                onPressed: () async {
                  final ok = await state.loadDefaultConfig();
                  if (!mounted) return;
                  if (ok) {
                    final next = state.scanConfig;
                    _applyDraftConfig(next, clearProfileSelection: false);
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Значения загружены с сервера'
                            : 'Не удалось получить /config/default',
                      ),
                    ),
                  );
                },
                child: const Text('Загрузить с сервера'),
              ),
              GradientButton(
                onPressed: validation.canSave
                    ? () {
                        final next = _previewConfig();
                        setState(() => _cfg = next);
                        state.setScanConfig(next);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Текущая конфигурация сохранена'),
                          ),
                        );
                      }
                    : null,
                child: const Text('Сохранить'),
              ),
              GhostButton(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                onPressed: () {
                  final def = ScanConfig.defaults();
                  _applyDraftConfig(def, clearProfileSelection: true);
                  state.setScanConfig(def);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Стандартный профиль восстановлен'),
                    ),
                  );
                },
                child: const Text('Вернуть стандартный'),
              ),
            ],
          ),
          if (!validation.canSave) ...[
            const SizedBox(height: 10),
            const HelpText(
              'Сохранение недоступно, пока в форме есть ошибки в числовых полях.',
            ),
          ],
          const SizedBox(height: 16),
          _toolbarBlock(
            title: 'Сохранённые профили',
            subtitle:
                'Можно выбрать сохранённый профиль, обновить его текущими значениями или создать новый из текущего конфига.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String?>(
                  key: ValueKey<String?>(
                    _selectedProfileId ?? '__current_profile__',
                  ),
                  initialValue: _selectedProfileId,
                  decoration: const InputDecoration(
                    labelText: 'Выбранный профиль',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Текущая конфигурация'),
                    ),
                    ...state.scanProfiles.map(
                      (profile) => DropdownMenuItem<String?>(
                        value: profile.id,
                        child: Text(profile.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => _selectProfile(state, value),
                ),
                if (selectedProfile != null &&
                    selectedProfile.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  HelpText(selectedProfile.note),
                ],
                const SizedBox(height: 12),
                UniformWrapGrid(
                  minItemWidth: 170,
                  maxColumns: 3,
                  children: [
                    GhostButton(
                      onPressed: () => _createProfile(state, preview),
                      child: const Text('Сохранить как новый'),
                    ),
                    GhostButton(
                      onPressed: selectedProfile == null
                          ? null
                          : () => _updateSelectedProfile(state, preview),
                      child: const Text('Обновить выбранный'),
                    ),
                    GhostButton(
                      onPressed: selectedProfile == null
                          ? null
                          : () =>
                              _deleteSelectedProfile(state, selectedProfile),
                      child: const Text('Удалить'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _toolbarBlock(
            title: 'Быстрые пресеты',
            subtitle:
                'Это быстрые шаблоны по типу цели. Они меняют текущую форму, но не затрагивают сохранённые профили.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UniformWrapGrid(
                  minItemWidth: 180,
                  maxColumns: 3,
                  children: scanConfigPresets
                      .where((preset) => preset.key != 'current')
                      .map(
                        (preset) => GhostButton(
                          onPressed: () => _applyPreset(preset.key),
                          child: Text(preset.label),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                HelpText(
                  'Сейчас форма ближе всего к профилю "${_activePresetLabel(preview)}". ${forecast.summary}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _toolbarBlock(
            title: 'Привязка профиля к цели',
            subtitle:
                'Для домена можно закрепить выбранный профиль. Мастер запуска подхватит его автоматически.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _bindingTarget,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Домен или URL для привязки',
                    hintText: 'https://service.example.com',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                UniformWrapGrid(
                  minItemWidth: 220,
                  maxColumns: 2,
                  children: [
                    GradientButton(
                      onPressed: selectedProfile == null
                          ? null
                          : () => _bindSelectedProfile(state, selectedProfile),
                      child: const Text('Привязать выбранный профиль'),
                    ),
                    GhostButton(
                      onPressed: _bindingTarget.text.trim().isEmpty
                          ? null
                          : () {
                              _bindingTarget.clear();
                              setState(() {});
                            },
                      child: const Text('Очистить поле'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (selectedProfile == null)
                  const HelpText(
                    'Сначала выберите или сохраните профиль, а потом привязывайте его к домену.',
                  )
                else
                  HelpText('Будет привязан профиль "${selectedProfile.name}".'),
                if (state.targetProfileBindings.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final binding in state.targetProfileBindings) ...[
                    _bindingRow(state, binding),
                    if (binding != state.targetProfileBindings.last)
                      const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _toolbarBlock(
            title: 'Сводка текущей конфигурации',
            subtitle:
                'Здесь видно отличия от стандартного профиля, прогноз по времени и общую оценку риска.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Pill(child: Text('Изменено: ${diff.length}')),
                    Pill(child: Text('Время: ${forecast.durationLabel}')),
                    Pill(child: Text('Нагрузка: ${forecast.loadLabel}')),
                    _riskPill(forecast.riskLabel),
                  ],
                ),
                const SizedBox(height: 10),
                Text(forecast.summary),
                const SizedBox(height: 10),
                Text(
                  'Отличия от стандартного профиля',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                if (diff.isEmpty)
                  const HelpText(
                      'Текущая конфигурация совпадает со стандартной.')
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final item in diff.take(6))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '${item.label}: ${item.currentValue} вместо ${item.defaultValue}',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      height: 1.35,
                                    ),
                          ),
                        ),
                      if (diff.length > 6)
                        HelpText('Ещё отличий: ${diff.length - 6}.'),
                    ],
                  ),
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Что стоит проверить',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 8),
                  for (final warning in warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• '),
                          Expanded(child: Text(warning)),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _passiveSection(_SettingsValidation validation) {
    if (!_hasPassiveMatches()) {
      return const SizedBox.shrink();
    }

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            title: 'Пассивные проверки',
            subtitle:
                'Доступность, заголовки, обход страниц и стандартные проверки экспозиции.',
          ),
          const SizedBox(height: 14),
          _configBlock(
            title: 'Обход и страницы',
            subtitle:
                'Эти параметры влияют на глубину перехода по ссылкам и на общий объём обхода.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                maxDepth: def.maxDepth,
                maxPages: def.maxPages,
              ),
            ),
            child: _fieldGrid(
              [
                if (_matchesSearch('пассивные проверки глубина обхода depth'))
                  _numberField(
                    _maxDepth,
                    fieldKey: 'maxDepth',
                    label: 'Глубина обхода',
                    help:
                        'Насколько далеко идти по ссылкам от стартовой страницы.',
                    range: 'Обычно 1-3. Выше 4 заметно удлиняет скан.',
                  ),
                if (_matchesSearch(
                    'пассивные проверки лимит страниц max pages'))
                  _numberField(
                    _maxPages,
                    fieldKey: 'maxPages',
                    label: 'Лимит страниц',
                    help:
                        'Сколько HTML-страниц разрешено обработать за один запуск.',
                    range: 'Обычно 20-60. Выше 80 уже тяжело для обычной цели.',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Сеть и ответы',
            subtitle:
                'Эти значения влияют на таймауты, объём скачиваемых ответов и поведение HTTP-клиента.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                timeoutSec: def.timeoutSec,
                maxResponseBytes: def.maxResponseBytes,
                userAgent: def.userAgent,
              ),
            ),
            child: _fieldGrid(
              [
                if (_matchesSearch(
                    'пассивные проверки таймаут запроса timeout'))
                  _numberField(
                    _timeoutSec,
                    fieldKey: 'timeoutSec',
                    label: 'Таймаут запроса, сек',
                    help: 'Сколько ждать ответ от цели перед ошибкой запроса.',
                    range: 'Обычно 5-20 секунд.',
                  ),
                if (_matchesSearch(
                    'пассивные проверки лимит ответа байт response bytes'))
                  _numberField(
                    _maxResponseBytes,
                    fieldKey: 'maxResponseBytes',
                    label: 'Лимит ответа, байт',
                    help:
                        'Ограничивает слишком крупные ответы и бережёт память.',
                    range: 'Обычно 300000-2000000 байт.',
                  ),
                if (_matchesSearch('пассивные проверки user-agent user agent'))
                  _textField(
                    _userAgent,
                    fieldKey: 'userAgent',
                    label: 'User-Agent',
                    help: 'Как сканер представляется цели при запросах.',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Политика обхода',
            subtitle:
                'Эти опции задают, как сканер относится к robots.txt, TLS и исключённым путям.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                excludePrefixes: def.excludePrefixes,
                respectRobots: def.respectRobots,
                verifyTls: def.verifyTls,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_matchesSearch('пассивные проверки robots robots.txt'))
                  _switchField(
                    value: _cfg.respectRobots,
                    onChanged: (value) => setState(
                      () => _cfg = _cfg.copyWith(respectRobots: value),
                    ),
                    title: 'Учитывать robots.txt',
                    subtitle:
                        'Оставьте включённым для осторожных запусков на внешних целях.',
                  ),
                if (_matchesSearch(
                    'пассивные проверки tls сертификаты verify tls'))
                  _switchField(
                    value: _cfg.verifyTls,
                    onChanged: (value) =>
                        setState(() => _cfg = _cfg.copyWith(verifyTls: value)),
                    title: 'Проверять TLS-сертификаты',
                    subtitle:
                        'Отключайте только для внутренних стендов и self-signed окружений.',
                  ),
                if (_matchesSearch(
                    'пассивные проверки исключенные префиксы exclude prefixes'))
                  _textField(
                    _excludePrefixes,
                    fieldKey: 'excludePrefixes',
                    label: 'Исключённые префиксы',
                    help:
                        'Пути через запятую. Всё, что начинается с них, сканер пропустит.',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Проверка содержимого',
            subtitle:
                'Это лимиты для дополнительных проверок директорий и чувствительных файлов.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                maxDirsToCheck: def.maxDirsToCheck,
                maxFilesToCheck: def.maxFilesToCheck,
              ),
            ),
            child: _fieldGrid(
              [
                if (_matchesSearch('пассивные проверки директории dirs'))
                  _numberField(
                    _maxDirsToCheck,
                    fieldKey: 'maxDirsToCheck',
                    label: 'Проверка директорий',
                    help:
                        'Сколько директорий можно дополнительно проверить на листинг.',
                    range: 'Обычно 6-20.',
                  ),
                if (_matchesSearch('пассивные проверки файлы files'))
                  _numberField(
                    _maxFilesToCheck,
                    fieldKey: 'maxFilesToCheck',
                    label: 'Проверка файлов',
                    help:
                        'Сколько чувствительных файлов сканер попробует проверить.',
                    range: 'Обычно 10-30.',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _activeSection(_SettingsValidation validation) {
    final active = _cfg.active;
    if (!_hasActiveMatches()) {
      return const SizedBox.shrink();
    }

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Активные проверки',
            subtitle:
                'Контролируемые запросы для методов, путей, XSS и SQL-ошибок.',
          ),
          const SizedBox(height: 14),
          _configBlock(
            title: 'Режим',
            subtitle:
                'Главный переключатель active-части. Если он выключен, запуск останется только пассивным.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                active: active.copyWith(enabled: def.active.enabled),
              ),
            ),
            child: _switchField(
              value: active.enabled,
              onChanged: (value) => setState(
                () => _cfg = _cfg.copyWith(
                  active: active.copyWith(enabled: value),
                ),
              ),
              title: 'Включить активные проверки',
              subtitle:
                  'Используйте это только там, где активные запросы разрешены.',
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Типы active-проверок',
            subtitle:
                'Здесь можно быстро ограничить состав активного запуска и убрать ненужные типы тестов.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                active: active.copyWith(
                  enableMethodTests: def.active.enableMethodTests,
                  enableXss: def.active.enableXss,
                  enableSqli: def.active.enableSqli,
                ),
              ),
            ),
            dimmed: !active.enabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_matchesSearch(
                    'активные проверки trace options методы method tests'))
                  _switchField(
                    value: active.enableMethodTests,
                    onChanged: active.enabled
                        ? (value) => setState(
                              () => _cfg = _cfg.copyWith(
                                active:
                                    active.copyWith(enableMethodTests: value),
                              ),
                            )
                        : null,
                    title: 'Проверять TRACE и OPTIONS',
                    subtitle:
                        'Методические тесты для лишних или рискованных методов.',
                  ),
                if (_matchesSearch('активные проверки xss отраженный ввод'))
                  _switchField(
                    value: active.enableXss,
                    onChanged: active.enabled
                        ? (value) => setState(
                              () => _cfg = _cfg.copyWith(
                                active: active.copyWith(enableXss: value),
                              ),
                            )
                        : null,
                    title: 'Искать отражённый ввод',
                    subtitle:
                        'Проверка на простые признаки отражения пользовательского ввода.',
                  ),
                if (_matchesSearch('активные проверки sqli sql ошибки'))
                  _switchField(
                    value: active.enableSqli,
                    onChanged: active.enabled
                        ? (value) => setState(
                              () => _cfg = _cfg.copyWith(
                                active: active.copyWith(enableSqli: value),
                              ),
                            )
                        : null,
                    title: 'Искать SQL-ошибки',
                    subtitle:
                        'Проверка на признаки SQL-ошибок и опасные ответы сервера.',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Лимиты active-нагрузки',
            subtitle:
                'Эти параметры сильнее всего влияют на время работы и на нагрузку на цель.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                active: active.copyWith(
                  maxRequests: def.active.maxRequests,
                  rateLimitMs: def.active.rateLimitMs,
                  maxFormTests: def.active.maxFormTests,
                  maxParamTests: def.active.maxParamTests,
                ),
              ),
            ),
            dimmed: !active.enabled,
            child: _fieldGrid(
              [
                if (_matchesSearch(
                    'активные проверки лимит активных запросов requests'))
                  _numberField(
                    _activeMaxRequests,
                    fieldKey: 'activeMaxRequests',
                    label: 'Лимит активных запросов',
                    help:
                        'Сколько активных HTTP-запросов можно сделать за запуск.',
                    range: 'Обычно 60-150. Выше 180 уже агрессивно.',
                    enabled: active.enabled,
                  ),
                if (_matchesSearch(
                    'активные проверки пауза между запросами rate limit'))
                  _numberField(
                    _activeRateLimitMs,
                    fieldKey: 'activeRateLimitMs',
                    label: 'Пауза между запросами, мс',
                    help:
                        'Чем меньше пауза, тем выше плотность active-запросов.',
                    range: 'Обычно 150-500 мс.',
                    enabled: active.enabled,
                  ),
                if (_matchesSearch('активные проверки максимум get-форм forms'))
                  _numberField(
                    _activeMaxFormTests,
                    fieldKey: 'activeMaxFormTests',
                    label: 'Максимум GET-форм',
                    help:
                        'Сколько форм с GET-параметрами можно дополнительно проверить.',
                    range: 'Обычно 3-10.',
                    enabled: active.enabled,
                  ),
                if (_matchesSearch(
                    'активные проверки максимум параметров params'))
                  _numberField(
                    _activeMaxParamTests,
                    fieldKey: 'activeMaxParamTests',
                    label: 'Максимум параметров',
                    help:
                        'Сколько параметров на цели можно использовать в активных эвристиках.',
                    range: 'Обычно 10-30.',
                    enabled: active.enabled,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'Пути для active-режима',
            subtitle:
                'Список служебных и типовых путей, которые проверяются дополнительно.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                active: active.copyWith(paths: def.active.paths),
              ),
            ),
            dimmed: !active.enabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _multilineField(
                  _activePaths,
                  fieldKey: 'activePaths',
                  label: 'Пути и директории, по одной строке',
                  help:
                      'Например /admin, /login, /swagger или /debug. Кнопка ниже позволяет подгрузить список из файла.',
                  enabled: active.enabled,
                  minLines: 4,
                ),
                const SizedBox(height: 10),
                UniformWrapGrid(
                  minItemWidth: 180,
                  maxColumns: 2,
                  children: [
                    GhostButton(
                      onPressed:
                          active.enabled ? _importActivePathsFromFile : null,
                      child: const Text('Загрузить из файла'),
                    ),
                    GhostButton(
                      onPressed:
                          active.enabled && _activePaths.text.trim().isNotEmpty
                              ? () {
                                  _activePaths.clear();
                                  setState(() {});
                                }
                              : null,
                      child: const Text('Очистить поле'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _configBlock(
            title: 'SQL-команды для проверки',
            subtitle:
                'Одна SQL-команда на строку. Эти значения используются в SQLi-проверках. Для команд с задержкой можно писать {{delay}}.',
            onReset: () => _resetBlock(
              (def) => _cfg.copyWith(
                active: active.copyWith(sqlPayloads: def.active.sqlPayloads),
              ),
            ),
            dimmed: !active.enabled || !active.enableSqli,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _multilineField(
                  _activeSqlPayloads,
                  fieldKey: 'activeSqlPayloads',
                  label: 'SQL-команды, по одной на строку',
                  help:
                      'Если поле пустое, сканер использует встроенный набор. Кнопка ниже позволяет подгрузить список из текстового файла.',
                  enabled: active.enabled && active.enableSqli,
                  minLines: 5,
                ),
                const SizedBox(height: 10),
                UniformWrapGrid(
                  minItemWidth: 180,
                  maxColumns: 2,
                  children: [
                    GhostButton(
                      onPressed: active.enabled && active.enableSqli
                          ? _importSqlPayloadsFromFile
                          : null,
                      child: const Text('Загрузить из файла'),
                    ),
                    GhostButton(
                      onPressed: active.enabled &&
                              active.enableSqli &&
                              _activeSqlPayloads.text.trim().isNotEmpty
                          ? () {
                              _activeSqlPayloads.clear();
                              setState(() {});
                            }
                          : null,
                      child: const Text('Очистить поле'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptySearchState() {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: const Text('По текущему запросу настройки не найдены.'),
    );
  }

  bool _matchesSearch(String text) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) {
      return true;
    }
    return text.toLowerCase().contains(query);
  }

  bool _hasPassiveMatches() {
    const labels = <String>[
      'обход глубина страницы лимит',
      'таймаут ответ байт user agent',
      'robots tls исключенные префиксы',
      'директории файлы',
    ];
    return labels.any(_matchesSearch);
  }

  bool _hasActiveMatches() {
    const labels = <String>[
      'active включить режим',
      'trace options xss sqli',
      'активные запросы пауза формы параметры',
      'список путей active paths директории import file',
      'sql payloads sqli команды файл импорт',
    ];
    return labels.any(_matchesSearch);
  }

  ScanConfig _previewConfig() {
    int parseInt(TextEditingController controller, int fallback) =>
        int.tryParse(controller.text.trim()) ?? fallback;

    List<String> splitCsvList(TextEditingController controller) {
      return controller.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    List<String> splitFlexibleList(TextEditingController controller) {
      return controller.text
          .split(RegExp(r'[\r\n,]+'))
          .map((e) => e.trim().replaceAll('\uFEFF', ''))
          .where((e) => e.isNotEmpty)
          .toList();
    }

    List<String> splitLineList(TextEditingController controller) {
      return controller.text
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim().replaceAll('\uFEFF', ''))
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final active = _cfg.active.copyWith(
      maxRequests: parseInt(_activeMaxRequests, _cfg.active.maxRequests),
      rateLimitMs: parseInt(_activeRateLimitMs, _cfg.active.rateLimitMs),
      maxFormTests: parseInt(_activeMaxFormTests, _cfg.active.maxFormTests),
      maxParamTests: parseInt(_activeMaxParamTests, _cfg.active.maxParamTests),
      paths: splitFlexibleList(_activePaths),
      sqlPayloads: splitLineList(_activeSqlPayloads),
    );

    return _cfg.copyWith(
      maxDepth: parseInt(_maxDepth, _cfg.maxDepth),
      maxPages: parseInt(_maxPages, _cfg.maxPages),
      timeoutSec: parseInt(_timeoutSec, _cfg.timeoutSec),
      maxResponseBytes: parseInt(_maxResponseBytes, _cfg.maxResponseBytes),
      userAgent: _userAgent.text.trim(),
      excludePrefixes: splitCsvList(_excludePrefixes),
      maxDirsToCheck: parseInt(_maxDirsToCheck, _cfg.maxDirsToCheck),
      maxFilesToCheck: parseInt(_maxFilesToCheck, _cfg.maxFilesToCheck),
      active: active,
    );
  }

  Widget _toolbarBlock({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          HelpText(subtitle),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _configBlock({
    required String title,
    required String subtitle,
    required VoidCallback onReset,
    required Widget child,
    bool dimmed = false,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  HelpText(subtitle),
                ],
              ),
            ),
            const SizedBox(width: 12),
            GhostButton(
              onPressed: onReset,
              child: const Text('Сбросить'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    );

    return SoftCard(
      child: dimmed
          ? Opacity(
              opacity: 0.68,
              child: content,
            )
          : content,
    );
  }

  Widget _fieldGrid(List<Widget> fields) {
    final visible = fields.where((field) => field is! SizedBox).toList();
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (constraints.maxWidth / 280).floor().clamp(1, 2).toInt();
        final rows = <List<Widget>>[];

        for (var index = 0; index < visible.length; index += columns) {
          final end = index + columns < visible.length
              ? index + columns
              : visible.length;
          rows.add(visible.sublist(index, end));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var itemIndex = 0;
                        itemIndex < rows[rowIndex].length;
                        itemIndex++) ...[
                      Expanded(child: rows[rowIndex][itemIndex]),
                      if (itemIndex != rows[rowIndex].length - 1)
                        const SizedBox(width: 12),
                    ],
                    for (var filler = rows[rowIndex].length;
                        filler < columns;
                        filler++) ...[
                      if (filler > 0) const SizedBox(width: 12),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
              if (rowIndex != rows.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _numberField(
    TextEditingController controller, {
    required String fieldKey,
    required String label,
    required String help,
    required String range,
    bool enabled = true,
  }) {
    final validation = _buildValidation(_previewConfig());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            errorText: validation.errors[fieldKey],
          ),
        ),
        const SizedBox(height: 6),
        HelpText('$help $range'),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller, {
    required String fieldKey,
    required String label,
    required String help,
    bool enabled = true,
  }) {
    final validation = _buildValidation(_previewConfig());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            errorText: validation.errors[fieldKey],
          ),
        ),
        const SizedBox(height: 6),
        HelpText(help),
      ],
    );
  }

  Widget _multilineField(
    TextEditingController controller, {
    required String fieldKey,
    required String label,
    required String help,
    bool enabled = true,
    int minLines = 4,
  }) {
    final validation = _buildValidation(_previewConfig());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          minLines: minLines,
          maxLines: minLines + 2,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: label,
            alignLabelWithHint: true,
            errorText: validation.errors[fieldKey],
          ),
        ),
        const SizedBox(height: 6),
        HelpText(help),
      ],
    );
  }

  Widget _switchField({
    required bool value,
    required ValueChanged<bool>? onChanged,
    required String title,
    required String subtitle,
  }) {
    return SwitchListTile.adaptive(
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
    );
  }

  Widget _bindingRow(AppState state, TargetProfileBinding binding) {
    final profile = state.scanProfileById(binding.profileId);
    final profileName = profile?.name ?? 'Профиль удалён';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    binding.host,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    profileName,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            GhostButton(
              onPressed: () async {
                await state.unbindProfileTarget(binding.host);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text('Привязка для ${binding.host} удалена')),
                );
              },
              child: const Text('Убрать'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _riskPill(String label) {
    final level = label.toLowerCase();
    final color = level.contains('без')
        ? const Color(0xFF2E7D32)
        : level.contains('агр')
            ? const Color(0xFFF57C00)
            : const Color(0xFF1976D2);

    return Pill(
      background: color.withValues(alpha: 0.12),
      outlined: false,
      child: Text(
        'Риск: $label',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Future<void> _importSqlPayloadsFromFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Text files',
          extensions: <String>['txt', 'sql', 'lst', 'list', 'csv'],
        ),
      ],
    );
    if (file == null) {
      return;
    }

    try {
      final content = await file.readAsString();
      final imported = content
          .split(RegExp(r'\r?\n'))
          .map((line) => line.trim().replaceAll('\uFEFF', ''))
          .where((line) => line.isNotEmpty)
          .toList();

      if (imported.isEmpty) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('В выбранном файле не найдено строк с payloads.'),
          ),
        );
        return;
      }

      final current = _activeSqlPayloads.text
          .split(RegExp(r'\r?\n'))
          .map((line) => line.trim().replaceAll('\uFEFF', ''))
          .where((line) => line.isNotEmpty)
          .toList();
      final merged = <String>[];
      final seen = <String>{};

      for (final value in [...current, ...imported]) {
        if (seen.add(value)) {
          merged.add(value);
        }
      }

      _activeSqlPayloads.text = merged.join('\n');
      setState(() {});
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Из файла добавлено строк: ${imported.length}.'),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось прочитать файл: $error'),
        ),
      );
    }
  }

  Future<void> _importActivePathsFromFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Text files',
          extensions: <String>['txt', 'list', 'lst', 'csv'],
        ),
      ],
    );
    if (file == null) {
      return;
    }

    try {
      final content = await file.readAsString();
      final imported = content
          .split(RegExp(r'[\r\n,]+'))
          .map((line) => line.trim().replaceAll('\uFEFF', ''))
          .where((line) => line.isNotEmpty)
          .toList();

      if (imported.isEmpty) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('В выбранном файле не найдено путей или директорий.'),
          ),
        );
        return;
      }

      final current = _activePaths.text
          .split(RegExp(r'[\r\n,]+'))
          .map((line) => line.trim().replaceAll('\uFEFF', ''))
          .where((line) => line.isNotEmpty)
          .toList();
      final merged = <String>[];
      final seen = <String>{};

      for (final value in [...current, ...imported]) {
        if (seen.add(value)) {
          merged.add(value);
        }
      }

      _activePaths.text = merged.join('\n');
      setState(() {});
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Из файла добавлено путей: ${imported.length}.'),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось прочитать файл: $error'),
        ),
      );
    }
  }

  SavedScanProfile? _selectedProfile(AppState state) {
    final selectedId = _selectedProfileId;
    if (selectedId == null || selectedId.isEmpty) {
      return null;
    }
    return state.scanProfileById(selectedId);
  }

  Future<void> _selectProfile(AppState state, String? id) async {
    final trimmed = id?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      setState(() => _selectedProfileId = null);
      return;
    }

    final profile = state.scanProfileById(trimmed);
    if (profile == null) {
      setState(() => _selectedProfileId = null);
      return;
    }

    setState(() {
      _selectedProfileId = profile.id;
      _cfg = profile.config;
      _applyToControllers(profile.config);
    });
  }

  Future<void> _createProfile(AppState state, ScanConfig preview) async {
    final data = await _openProfileDialog();
    if (!mounted || data == null) {
      return;
    }

    final now = DateTime.now().toUtc();
    final profile = SavedScanProfile(
      id: now.microsecondsSinceEpoch.toString(),
      name: data.name,
      note: data.note,
      config: preview,
      createdAt: now,
      updatedAt: now,
    );
    final ok = await state.saveScanProfile(profile);
    if (!mounted) return;
    if (ok) {
      setState(() => _selectedProfileId = profile.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Профиль "${profile.name}" сохранён')),
      );
    }
  }

  Future<void> _updateSelectedProfile(
    AppState state,
    ScanConfig preview,
  ) async {
    final selected = _selectedProfile(state);
    if (selected == null) {
      return;
    }

    final next = selected.copyWith(
      config: preview,
      updatedAt: DateTime.now().toUtc(),
    );
    final ok = await state.saveScanProfile(next);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Профиль "${selected.name}" обновлён')),
      );
    }
  }

  Future<void> _deleteSelectedProfile(
    AppState state,
    SavedScanProfile profile,
  ) async {
    final shouldDelete = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Удалить профиль'),
            content:
                Text('Профиль "${profile.name}" будет удалён. Продолжить?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Отмена'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Удалить'),
              ),
            ],
          ),
        ) ??
        false;
    if (!shouldDelete) {
      return;
    }

    await state.deleteScanProfile(profile.id);
    if (!mounted) return;
    setState(() => _selectedProfileId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Профиль "${profile.name}" удалён')),
    );
  }

  Future<void> _bindSelectedProfile(
    AppState state,
    SavedScanProfile profile,
  ) async {
    final ok = await state.bindProfileToTarget(
      rawTarget: _bindingTarget.text,
      profileId: profile.id,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Профиль "${profile.name}" привязан к цели'
              : 'Не удалось определить хост для привязки',
        ),
      ),
    );
  }

  Future<_ProfileFormData?> _openProfileDialog() async {
    final name = TextEditingController();
    final note = TextEditingController();

    final result = await showDialog<_ProfileFormData?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Новый профиль'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Название профиля'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              decoration: const InputDecoration(
                labelText: 'Короткая заметка',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () {
              final trimmedName = name.text.trim();
              if (trimmedName.isEmpty) {
                return;
              }
              Navigator.of(context).pop(
                _ProfileFormData(
                  name: trimmedName,
                  note: note.text.trim(),
                ),
              );
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    name.dispose();
    note.dispose();
    return result;
  }

  void _applyPreset(String key) {
    final next = presetConfig(key, current: _previewConfig());
    _applyDraftConfig(next, clearProfileSelection: true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Применён пресет "${_presetLabel(key)}"')),
    );
  }

  String _activePresetLabel(ScanConfig config) {
    for (final preset
        in scanConfigPresets.where((item) => item.key != 'current')) {
      final presetCfg = presetConfig(preset.key, current: config);
      if (scanConfigDiff(config, base: presetCfg).isEmpty) {
        return preset.label;
      }
    }
    return 'Пользовательский';
  }

  String _presetLabel(String key) {
    for (final preset in scanConfigPresets) {
      if (preset.key == key) {
        return preset.label;
      }
    }
    return key;
  }

  void _resetBlock(ScanConfig Function(ScanConfig defaults) builder) {
    final next = builder(ScanConfig.defaults());
    _applyDraftConfig(next, clearProfileSelection: false);
  }

  void _applyDraftConfig(ScanConfig next,
      {required bool clearProfileSelection}) {
    setState(() {
      _cfg = next;
      _applyToControllers(next);
      if (clearProfileSelection) {
        _selectedProfileId = null;
      }
    });
  }

  _SettingsValidation _buildValidation(ScanConfig preview) {
    final errors = <String, String>{};
    final warnings = <String>{};

    void validateInt(
      String key,
      TextEditingController controller, {
      required int min,
      required int max,
      required String label,
      int? recommendedMin,
      int? recommendedMax,
    }) {
      final raw = controller.text.trim();
      if (raw.isEmpty) {
        errors[key] = '$label не может быть пустым';
        return;
      }
      final value = int.tryParse(raw);
      if (value == null) {
        errors[key] = '$label должен быть целым числом';
        return;
      }
      if (value < min || value > max) {
        errors[key] = 'Допустимый диапазон: $min-$max';
        return;
      }
      if (recommendedMin != null && value < recommendedMin) {
        warnings.add('$label ниже обычного диапазона.');
      }
      if (recommendedMax != null && value > recommendedMax) {
        warnings.add('$label выше обычного диапазона.');
      }
    }

    validateInt(
      'maxDepth',
      _maxDepth,
      min: 1,
      max: 8,
      label: 'Глубина обхода',
      recommendedMin: 1,
      recommendedMax: 3,
    );
    validateInt(
      'maxPages',
      _maxPages,
      min: 1,
      max: 1000,
      label: 'Лимит страниц',
      recommendedMin: 20,
      recommendedMax: 80,
    );
    validateInt(
      'timeoutSec',
      _timeoutSec,
      min: 1,
      max: 120,
      label: 'Таймаут',
      recommendedMin: 5,
      recommendedMax: 20,
    );
    validateInt(
      'maxResponseBytes',
      _maxResponseBytes,
      min: 1024,
      max: 20000000,
      label: 'Лимит ответа',
      recommendedMin: 200000,
      recommendedMax: 5000000,
    );
    validateInt(
      'maxDirsToCheck',
      _maxDirsToCheck,
      min: 0,
      max: 200,
      label: 'Проверка директорий',
      recommendedMin: 4,
      recommendedMax: 20,
    );
    validateInt(
      'maxFilesToCheck',
      _maxFilesToCheck,
      min: 0,
      max: 200,
      label: 'Проверка файлов',
      recommendedMin: 8,
      recommendedMax: 30,
    );
    validateInt(
      'activeMaxRequests',
      _activeMaxRequests,
      min: 0,
      max: 500,
      label: 'Лимит активных запросов',
      recommendedMin: 40,
      recommendedMax: 180,
    );
    validateInt(
      'activeRateLimitMs',
      _activeRateLimitMs,
      min: 50,
      max: 10000,
      label: 'Пауза между запросами',
      recommendedMin: 150,
      recommendedMax: 600,
    );
    validateInt(
      'activeMaxFormTests',
      _activeMaxFormTests,
      min: 0,
      max: 100,
      label: 'Максимум GET-форм',
      recommendedMin: 2,
      recommendedMax: 10,
    );
    validateInt(
      'activeMaxParamTests',
      _activeMaxParamTests,
      min: 0,
      max: 200,
      label: 'Максимум параметров',
      recommendedMin: 5,
      recommendedMax: 30,
    );

    if (_userAgent.text.trim().isEmpty) {
      errors['userAgent'] = 'User-Agent не должен быть пустым';
    }
    if (preview.active.enabled &&
        !preview.active.enableMethodTests &&
        !preview.active.enableXss &&
        !preview.active.enableSqli) {
      warnings.add('Активные проверки включены, но все типы тестов выключены.');
    }
    if (preview.active.enabled && preview.active.paths.isEmpty) {
      warnings.add('Активные проверки включены, но список путей пуст.');
    }
    if (preview.active.enableSqli && preview.active.sqlPayloads.isEmpty) {
      warnings.add(
        'Список SQL-команд пустой: будут использованы встроенные значения.',
      );
    }
    if (preview.active.sqlPayloads.length > 20) {
      warnings.add(
        'Список SQL-команд очень длинный: это заметно увеличит число active-запросов.',
      );
    }

    return _SettingsValidation(
      errors: errors,
      warnings: warnings.toList(),
    );
  }

  void _applyToControllers(ScanConfig cfg) {
    _maxDepth.text = '${cfg.maxDepth}';
    _maxPages.text = '${cfg.maxPages}';
    _timeoutSec.text = '${cfg.timeoutSec}';
    _maxResponseBytes.text = '${cfg.maxResponseBytes}';
    _userAgent.text = cfg.userAgent;
    _excludePrefixes.text = cfg.excludePrefixes.join(', ');
    _maxDirsToCheck.text = '${cfg.maxDirsToCheck}';
    _maxFilesToCheck.text = '${cfg.maxFilesToCheck}';

    _activeMaxRequests.text = '${cfg.active.maxRequests}';
    _activeRateLimitMs.text = '${cfg.active.rateLimitMs}';
    _activeMaxFormTests.text = '${cfg.active.maxFormTests}';
    _activeMaxParamTests.text = '${cfg.active.maxParamTests}';
    _activePaths.text = cfg.active.paths.join('\n');
    _activeSqlPayloads.text = cfg.active.sqlPayloads.join('\n');
  }
}

class _SettingsValidation {
  const _SettingsValidation({
    required this.errors,
    required this.warnings,
  });

  final Map<String, String> errors;
  final List<String> warnings;

  bool get canSave => errors.isEmpty;
}

class _ProfileFormData {
  const _ProfileFormData({
    required this.name,
    required this.note,
  });

  final String name;
  final String note;
}
