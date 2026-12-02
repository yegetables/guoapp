import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../local_store.dart';
import 'gate_log.dart';
import 'study_data.dart';
import 'study_diagnostics.dart';
import 'study_gate.dart';
import 'study_store.dart';

class _StudyPalette {
  const _StudyPalette({
    required this.mist,
    required this.ink,
    required this.pine,
    required this.muted,
    required this.line,
    required this.paper,
    required this.card,
    required this.brightness,
  });

  final Color mist;
  final Color ink;
  final Color pine;
  final Color muted;
  final Color line;
  final Color paper;
  final Color card;
  final Brightness brightness;

  static const light = _StudyPalette(
    mist: Color(0xFFF3F6F7),
    ink: Color(0xFF172B36),
    pine: Color(0xFF2D6A5B),
    muted: Color(0xFF6B7881),
    line: Color(0xFFE3E9EB),
    paper: Color(0xFFF1F8F4),
    card: Colors.white,
    brightness: Brightness.light,
  );

  static const dark = _StudyPalette(
    mist: Color(0xFF0E1417),
    ink: Color(0xFFE6EEF2),
    pine: Color(0xFF5FB59B),
    muted: Color(0xFF93A4AC),
    line: Color(0xFF243136),
    paper: Color(0xFF14201E),
    card: Color(0xFF182226),
    brightness: Brightness.dark,
  );
}

_StudyPalette _paletteOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? _StudyPalette.dark
    : _StudyPalette.light;

const _tabs = ['学习', '课程', '发现', '我的'];
const _tabIcons = [
  Icons.menu_book_rounded,
  Icons.auto_stories_rounded,
  Icons.explore_rounded,
  Icons.person_outline_rounded,
];

const _weekdayNames = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _weekdayShort = ['一', '二', '三', '四', '五', '六', '日'];

const _joinedSubject = '艺术鉴赏';
const _joinedTitle = '走进镜头里的世界';
const _joinedGlyph = '艺';
const _joinedColor = 0xFF6C5B8E;
const _joinedLessons = 8;

class StudyCoverPage extends StatefulWidget {
  const StudyCoverPage({
    super.key,
    required this.onUnlock,
    this.version = '',
    this.store,
  });

  final VoidCallback onUnlock;
  final String version;
  final LocalStore? store;

  @override
  State<StudyCoverPage> createState() => _StudyCoverPageState();
}

class _StudyCoverPageState extends State<StudyCoverPage>
    with WidgetsBindingObserver {
  final _store = StudyStore();
  final _gate = StudyGate.shared;
  final _catalogKey = GlobalKey<_StudyCatalogState>();
  var _record = const StudyRecord();
  var _tab = '学习';
  String? _courseId;
  String? _lessonId;
  var _notesOpen = false;
  Timer? _studyTimer;
  Timer? _cardTimer;
  var _studyMark = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    unawaited(
      _gate.load().then((_) {
        if (mounted) setState(_syncCardTimer);
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _studyTimer?.cancel();
    _cardTimer?.cancel();
    super.dispose();
  }

  void _syncCardTimer() {
    _cardTimer?.cancel();
    _cardTimer = null;
    final left = _gate.window;
    if (left == null) return;
    _cardTimer = Timer(left, () {
      if (!mounted) return;
      GateLog.add('gate card expire');
      setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_lessonId != null) _startStudyTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stopStudyTimer();
    }
  }

  Future<void> _load() async {
    final record = await _store.load();
    if (mounted) setState(() => _record = record);
  }

  void _edit(StudyRecord Function(StudyRecord record) change) {
    final next = change(_record);
    setState(() => _record = next);
    unawaited(_store.save(next));
  }

  void _startStudyTimer() {
    _studyMark = DateTime.now();
    _studyTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => _flushStudy(),
    );
  }

  void _flushStudy() {
    if (_studyTimer == null) return;
    final now = DateTime.now();
    final seconds = now.difference(_studyMark).inSeconds;
    if (seconds <= 0) return;
    _studyMark = _studyMark.add(Duration(seconds: seconds));
    _edit((record) => record.addSeconds(now, seconds));
  }

  void _stopStudyTimer() {
    if (_studyTimer == null) return;
    _flushStudy();
    _studyTimer?.cancel();
    _studyTimer = null;
  }

  void _openLesson(String id) {
    if (_lessonId == null) _startStudyTimer();
    _edit((record) => record.copyWith(lastLesson: id));
    setState(() => _lessonId = id);
  }

  void _closeLesson() {
    _stopStudyTimer();
    setState(() => _lessonId = null);
  }

  void _openTab(String tab) => setState(() => _tab = tab);

  bool get _subpageOpen => _lessonId != null || _courseId != null || _notesOpen;

  void _closeSubpage() {
    if (_lessonId != null) {
      _closeLesson();
    } else if (_notesOpen) {
      setState(() => _notesOpen = false);
    } else if (_courseId != null) {
      setState(() => _courseId = null);
    }
  }

  Future<void> _openJoin() async {
    final unlock = await showDialog<bool>(
      context: context,
      builder: (_) => Theme(
        data: _studyTheme(_paletteOf(context)),
        child: _StudyGateDialog(storeOf: () => widget.store),
      ),
    );
    if (!mounted || unlock != true) return;
    GateLog.add('gate card join');
    setState(_syncCardTimer);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已加入课程')));
  }

  void _openJoinedCourse() {
    if (!_gate.joined) return;
    GateLog.add('gate card open');
    widget.onUnlock();
  }

  Future<void> _openGrace() async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => Theme(
        data: _studyTheme(_paletteOf(context)),
        child: _StudyGraceDialog(current: _gate.graceMinutes),
      ),
    );
    if (!mounted || minutes == null) return;
    await _gate.setGraceMinutes(minutes);
    if (mounted) setState(() {});
  }

  Future<void> _openDiagnostics() async {
    await showDialog<void>(
      context: context,
      builder: (_) => Theme(
        data: _studyTheme(_paletteOf(context)),
        child: const StudyDiagnosticsDialog(),
      ),
    );
  }

  Future<void> _openGoal() async {
    final goal = await showDialog<int>(
      context: context,
      builder: (_) => Theme(
        data: _studyTheme(_paletteOf(context)),
        child: _StudyGoalDialog(current: _record.goalMinutes),
      ),
    );
    if (mounted && goal != null) {
      _edit((record) => record.copyWith(goalMinutes: goal));
    }
  }

  Future<void> _openNickname() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => Theme(
        data: _studyTheme(_paletteOf(context)),
        child: _StudyNicknameDialog(current: _record.nickname),
      ),
    );
    if (mounted && name != null) {
      _edit((record) => record.copyWith(nickname: name));
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncCardTimer();
    final course = studyCourses
        .where((item) => item.id == _courseId)
        .firstOrNull;
    final lesson = studyLessons
        .where((item) => item.id == _lessonId)
        .firstOrNull;
    return Theme(
      data: _studyTheme(_paletteOf(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              _paletteOf(context).brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: _paletteOf(context).brightness,
          systemNavigationBarColor: _paletteOf(context).mist,
          systemNavigationBarIconBrightness:
              _paletteOf(context).brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: PopScope(
          canPop: !_subpageOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _closeSubpage();
          },
          child: Scaffold(
            backgroundColor: _paletteOf(context).mist,
            body: SafeArea(
              child: lesson != null
                  ? _StudyReader(
                      key: ValueKey(lesson.id),
                      lesson: lesson,
                      record: _record,
                      edit: _edit,
                      onBack: _closeLesson,
                      onNext: _openLesson,
                    )
                  : _notesOpen
                  ? _StudyNotes(
                      record: _record,
                      onBack: () => setState(() => _notesOpen = false),
                      onOpen: _openLesson,
                    )
                  : course != null
                  ? _StudyCoursePage(
                      course: course,
                      record: _record,
                      onBack: () => setState(() => _courseId = null),
                      onOpen: _openLesson,
                    )
                  : _tabsView(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabsView() => Column(
    children: [
      Expanded(
        child: IndexedStack(
          index: _tabs.indexOf(_tab),
          children: [
            _StudyHome(
              record: _record,
              onOpen: _openLesson,
              onCourses: () => _openTab('课程'),
              onSearch: () {
                _openTab('课程');
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _catalogKey.currentState?.focusSearch(),
                );
              },
              onGoal: _openGoal,
            ),
            _StudyCatalog(
              key: _catalogKey,
              record: _record,
              joined: _gate.joined,
              onOpen: (id) => setState(() => _courseId = id),
              onOpenJoined: _openJoinedCourse,
              onJoin: _openJoin,
            ),
            _StudyDiscover(onOpen: (id) => setState(() => _courseId = id)),
            _StudyProfile(
              record: _record,
              version: widget.version,
              protected: widget.store?.profile.protected ?? false,
              graceMinutes: _gate.graceMinutes,
              onNotes: () => setState(() => _notesOpen = true),
              onGoal: _openGoal,
              onName: _openNickname,
              onGrace: _openGrace,
              onDiagnostics: _openDiagnostics,
            ),
          ],
        ),
      ),
      _StudyTabBar(selected: _tab, onSelect: _openTab),
    ],
  );
}

ThemeData _studyTheme(_StudyPalette palette) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: palette.pine,
        brightness: palette.brightness,
      ).copyWith(
        primary: palette.pine,
        onPrimary: Colors.white,
        primaryContainer: palette.brightness == Brightness.dark
            ? const Color(0xFF1E3A33)
            : const Color(0xFFE7F1ED),
        onPrimaryContainer: palette.pine,
        secondaryContainer: palette.brightness == Brightness.dark
            ? const Color(0xFF1E3A33)
            : const Color(0xFFE7F1ED),
        onSecondaryContainer: palette.pine,
        surface: palette.card,
        onSurface: palette.ink,
        onSurfaceVariant: palette.muted,
        outline: palette.line,
        error: palette.brightness == Brightness.dark
            ? const Color(0xFFFFB4AB)
            : const Color(0xFFB3261E),
      );
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: palette.mist,
    colorScheme: scheme,
  );
}

class _StudyTabBar extends StatelessWidget {
  const _StudyTabBar({required this.selected, required this.onSelect});

  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Material(
    color: _paletteOf(context).card,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          for (final (index, label) in _tabs.indexed)
            Expanded(
              child: Semantics(
                selected: selected == label,
                button: true,
                child: InkWell(
                  onTap: () => onSelect(label),
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 56,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 30,
                          decoration: BoxDecoration(
                            color: selected == label
                                ? const Color(0xFFE9F2EE)
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            _tabIcons[index],
                            size: 22,
                            color: selected == label
                                ? _paletteOf(context).pine
                                : _paletteOf(context).muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 11,
                            color: selected == label
                                ? _paletteOf(context).pine
                                : _paletteOf(context).muted,
                            fontWeight: selected == label
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _StudyHome extends StatelessWidget {
  const _StudyHome({
    required this.record,
    required this.onOpen,
    required this.onCourses,
    required this.onSearch,
    required this.onGoal,
  });

  final StudyRecord record;
  final ValueChanged<String> onOpen;
  final VoidCallback onCourses;
  final VoidCallback onSearch;
  final VoidCallback onGoal;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    return SingleChildScrollView(
      key: const PageStorageKey('study-home'),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(
                Icons.auto_stories_rounded,
                size: 25,
                color: _paletteOf(context).pine,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  '青禾学堂',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: onSearch,
                tooltip: '搜索课程',
                icon: Icon(
                  Icons.search_rounded,
                  color: _paletteOf(context).ink,
                ),
              ),
            ],
          ),
          _StudyLessonSpotlight(record: record, onOpen: onOpen),
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '学习记录',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _paletteOf(context).ink,
                    ),
                  ),
                ),
                Text(
                  '${today.month}月${today.day}日 ${_weekdayNames[today.weekday - 1]}',
                  style: TextStyle(
                    fontSize: 12,
                    color: _paletteOf(context).muted,
                  ),
                ),
              ],
            ),
          ),
          Row(
            spacing: 9,
            children: [
              Expanded(
                child: _StudyMetric('${record.minutesOn(today)}', '今日分钟'),
              ),
              Expanded(
                child: _StudyMetric('${record.completedLessons}', '已学课时'),
              ),
              Expanded(child: _StudyMetric('${record.notes.length}', '学习笔记')),
            ],
          ),
          _StudySection('我的课程', action: '全部课程', onAction: onCourses),
          for (final course in studyCourses)
            _StudyCourseCard(
              course: course,
              record: record,
              onClick: () => onOpen(
                course.lessons
                        .where(
                          (lesson) => !record.completed.contains(lesson.id),
                        )
                        .firstOrNull
                        ?.id ??
                    course.lessons.first.id,
              ),
            ),
          _StudySection(
            '本周记录',
            action: '目标 ${record.goalMinutes} 分钟 / 天',
            onAction: onGoal,
          ),
          Row(
            spacing: 5,
            children: [
              for (var offset = 0; offset < 7; offset++)
                Expanded(
                  child: _StudyWeekCell(
                    day: _weekStart(today).add(Duration(days: offset)),
                    today: today,
                    learned:
                        (record.seconds[studyDayKey(
                              _weekStart(today).add(Duration(days: offset)),
                            )] ??
                            0) >
                        0,
                    label: _weekdayShort[offset],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

DateTime _weekStart(DateTime day) =>
    DateTime(day.year, day.month, day.day - (day.weekday - 1));

class _StudyWeekCell extends StatelessWidget {
  const _StudyWeekCell({
    required this.day,
    required this.today,
    required this.learned,
    required this.label,
  });

  final DateTime day;
  final DateTime today;
  final bool learned;
  final String label;

  bool get _isToday =>
      day.year == today.year &&
      day.month == today.month &&
      day.day == today.day;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: learned ? _paletteOf(context).pine : _paletteOf(context).card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: _isToday ? _paletteOf(context).pine : Colors.transparent,
      ),
    ),
    child: Column(
      spacing: 7,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: learned
                ? Colors.white.withValues(alpha: 0.65)
                : _paletteOf(context).muted,
          ),
        ),
        Text(
          '${day.day}',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: learned ? Colors.white : _paletteOf(context).ink,
          ),
        ),
      ],
    ),
  );
}

class _StudyLessonSpotlight extends StatelessWidget {
  const _StudyLessonSpotlight({required this.record, required this.onOpen});

  final StudyRecord record;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final next = suggestedLesson(record);
    final course = studyCourses.firstWhere(
      (item) => item.lessons.any((lesson) => lesson.id == next.id),
    );
    final action = record.completed.contains(next.id)
        ? '复习本课'
        : next.id == record.lastLesson
        ? '继续学习'
        : record.completedLessons > 0
        ? '学习下一课'
        : '开始学习';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: _paletteOf(context).pine,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onOpen(next.id),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.menu_book_rounded,
                      size: 18,
                      color: _paletteOf(context).paper,
                    ),
                    Expanded(
                      child: Text(
                        course.title,
                        style: TextStyle(
                          fontSize: 13,
                          height: 19 / 13,
                          color: _paletteOf(context).paper,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    next.title,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 33 / 24,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'serif',
                      color: Colors.white,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '第 ${course.lessons.indexOf(next) + 1} / ${course.lessons.length} 课 · '
                    '阅读约 ${next.minutes} 分钟',
                    style: TextStyle(
                      fontSize: 12,
                      height: 18 / 12,
                      color: _paletteOf(context).paper,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _paletteOf(context).paper,
                      shape: BoxShape.rectangle,
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 7,
                      children: [
                        Text(
                          action,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _paletteOf(context).pine,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: _paletteOf(context).pine,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StudyCatalog extends StatefulWidget {
  const _StudyCatalog({
    super.key,
    required this.record,
    required this.joined,
    required this.onOpen,
    required this.onOpenJoined,
    required this.onJoin,
  });

  final StudyRecord record;
  final bool joined;
  final ValueChanged<String> onOpen;
  final VoidCallback onOpenJoined;
  final VoidCallback onJoin;

  @override
  State<_StudyCatalog> createState() => _StudyCatalogState();
}

class _StudyCatalogState extends State<_StudyCatalog> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  var _filter = '全部';

  void focusSearch() {
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _matchesStatus(StudyCourse course, String status) {
    final progress = widget.record.progressOf(course);
    return switch (status) {
      '未开始' => progress == 0,
      '学习中' => progress > 0 && progress < 1,
      '已完成' => progress == 1,
      _ => true,
    };
  }

  bool _joinedMatches(String status) =>
      widget.joined && (status == '全部' || status == '未开始');

  bool _joinedInQuery(String query) =>
      query.isEmpty ||
      '$_joinedSubject $_joinedTitle 影视 鉴赏'.toLowerCase().contains(query);

  int _count(String status) =>
      studyCourses.where((course) => _matchesStatus(course, status)).length +
      (_joinedMatches(status) ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim().toLowerCase();
    final matches = studyCourses.where((course) {
      if (!_matchesStatus(course, _filter)) return false;
      if (query.isEmpty) return true;
      return '${course.subject} ${course.title} '
              '${course.lessons.map((lesson) => lesson.title).join(' ')}'
          .toLowerCase()
          .contains(query);
    }).toList();
    final joinedVisible = _joinedMatches(_filter) && _joinedInQuery(query);
    final totalCourses = studyCourses.length + (widget.joined ? 1 : 0);
    final totalLessons =
        studyLessons.length + (widget.joined ? _joinedLessons : 0);
    return SingleChildScrollView(
      key: const PageStorageKey('study-catalog'),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _StudyTitle(
                  '我的课程',
                  '$totalCourses 门课程 · $totalLessons 个课时',
                ),
              ),
              IconButton(
                onPressed: widget.onJoin,
                tooltip: '加入新课程',
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  color: _paletteOf(context).pine,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: TextField(
              controller: _query,
              focusNode: _focus,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _focus.unfocus(),
              decoration: InputDecoration(
                hintText: '搜索课程或课时',
                hintStyle: const TextStyle(fontSize: 14),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(_query.clear),
                        tooltip: '清空课程关键词',
                        icon: const Icon(Icons.close_rounded),
                      ),
                filled: true,
                fillColor: _paletteOf(context).card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: _paletteOf(context).line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: _paletteOf(context).line),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final status in const ['全部', '未开始', '学习中', '已完成'])
                FilterChip(
                  selected: _filter == status,
                  onSelected: (_) {
                    setState(() => _filter = status);
                    _focus.unfocus();
                  },
                  label: Text(
                    '$status ${_count(status)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final course in matches)
            _StudyCourseCard(
              course: course,
              record: widget.record,
              onClick: () => widget.onOpen(course.id),
            ),
          if (joinedVisible)
            _StudyJoinedCard(
              subject: _joinedSubject,
              title: _joinedTitle,
              glyph: _joinedGlyph,
              color: _joinedColor,
              lessons: _joinedLessons,
              onClick: widget.onOpenJoined,
            ),
          if (matches.isEmpty && !joinedVisible)
            _StudyPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    query.isEmpty ? '暂无「$_filter」课程' : '没有找到匹配的课程',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _paletteOf(context).ink,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _query.clear();
                      setState(() => _filter = '全部');
                      _focus.unfocus();
                    },
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    child: const Text('查看全部课程'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 24),
            child: OutlinedButton.icon(
              onPressed: widget.onJoin,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('加入新课程'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudyCoursePage extends StatelessWidget {
  const _StudyCoursePage({
    required this.course,
    required this.record,
    required this.onBack,
    required this.onOpen,
  });

  final StudyCourse course;
  final StudyRecord record;
  final VoidCallback onBack;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => _StudyScrollPage(
    title: '课程详情',
    onBack: onBack,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          course.subject,
          style: TextStyle(fontSize: 12, color: Color(course.color)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          course.title,
          style: const TextStyle(
            fontSize: 26,
            height: 34 / 26,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      Text(
        course.intro,
        style: TextStyle(
          fontSize: 14,
          height: 23 / 14,
          color: _paletteOf(context).muted,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 20),
        child: Text(
          '${course.lessons.length} 课时 · 已完成 '
          '${course.lessons.where((lesson) => record.completed.contains(lesson.id)).length} 课时',
          style: TextStyle(fontSize: 12, color: _paletteOf(context).pine),
        ),
      ),
      for (final (index, lesson) in course.lessons.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _StudyPanel(
            onTap: () => onOpen(lesson.id),
            child: Row(
              children: [
                SizedBox(
                  width: 38,
                  child: Text(
                    '${index + 1}'.padLeft(2, '0'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: _paletteOf(context).pine,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lesson.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          record.completed.contains(lesson.id)
                              ? '已完成'
                              : '阅读约 ${lesson.minutes} 分钟',
                          style: TextStyle(
                            fontSize: 12,
                            color: _paletteOf(context).muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  record.completed.contains(lesson.id)
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  size: 20,
                  color: _paletteOf(context).pine,
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _StudyReader extends StatefulWidget {
  const _StudyReader({
    super.key,
    required this.lesson,
    required this.record,
    required this.edit,
    required this.onBack,
    required this.onNext,
  });

  final StudyLesson lesson;
  final StudyRecord record;
  final void Function(StudyRecord Function(StudyRecord record) change) edit;
  final VoidCallback onBack;
  final ValueChanged<String> onNext;

  @override
  State<_StudyReader> createState() => _StudyReaderState();
}

class _StudyReaderState extends State<_StudyReader> {
  late final TextEditingController _note = TextEditingController(
    text: widget.record.notes[widget.lesson.id] ?? '',
  );
  int? _choice;
  var _saved = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final record = widget.record;
    final course = studyCourses.firstWhere(
      (item) => item.lessons.any((other) => other.id == lesson.id),
    );
    final index = course.lessons.indexOf(lesson);
    return _StudyScrollPage(
      title: '阅读课堂',
      onBack: widget.onBack,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            course.subject,
            style: TextStyle(fontSize: 12, color: _paletteOf(context).pine),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Text(
            lesson.title,
            style: const TextStyle(
              fontSize: 26,
              height: 35 / 26,
              fontWeight: FontWeight.bold,
              fontFamily: 'serif',
            ),
          ),
        ),
        Text(
          '阅读约 ${lesson.minutes} 分钟 · '
          '${record.completed.contains(lesson.id) ? '已完成' : '未完成'}',
          style: TextStyle(fontSize: 12, color: _paletteOf(context).muted),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: SelectionArea(
            child: Column(
              spacing: 18,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final paragraph in lesson.paragraphs)
                  Text(
                    paragraph,
                    style: TextStyle(
                      fontSize: 16,
                      height: 29 / 16,
                      color: _paletteOf(context).ink,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const _StudySection('随堂小测'),
        _StudyPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                lesson.check.question,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (final (option, text) in lesson.check.options.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: _StudyQuizOption(
                    label: String.fromCharCode(65 + option),
                    text: text,
                    selected: _choice == option,
                    wrong: _choice == option && option != lesson.check.answer,
                    onTap: () => setState(() => _choice = option),
                  ),
                ),
              if (_choice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '${_choice == lesson.check.answer ? '回答正确。' : '再想一想。'}${lesson.check.explanation}',
                    style: TextStyle(
                      fontSize: 13,
                      height: 21 / 13,
                      color: _paletteOf(context).pine,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const _StudySection('学习笔记'),
        TextField(
          controller: _note,
          minLines: 3,
          maxLines: 8,
          onChanged: (_) => setState(() => _saved = false),
          inputFormatters: [LengthLimitingTextInputFormatter(4000)],
          decoration: InputDecoration(
            labelText: '本课笔记',
            hintText: '记下一个概念，或写出自己的理解。',
            hintStyle: const TextStyle(fontSize: 14),
            filled: true,
            fillColor: _paletteOf(context).card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _paletteOf(context).line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _paletteOf(context).line),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              widget.edit((record) => record.setNote(lesson.id, _note.text));
              setState(() => _saved = true);
            },
            child: Text(_saved ? '笔记已保存' : '保存笔记'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(
            onPressed: () =>
                widget.edit((record) => record.toggleComplete(lesson.id)),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: Text(
              record.completed.contains(lesson.id) ? '已完成（点击取消）' : '标记本课已学完',
            ),
          ),
        ),
        if (index < course.lessons.length - 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton(
              onPressed: () => widget.onNext(course.lessons[index + 1].id),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: const Text('学习下一课'),
            ),
          ),
        Padding(
          padding: EdgeInsets.only(top: 16, bottom: 24),
          child: Text(
            '学习进度与笔记保存在这台设备上。',
            style: TextStyle(fontSize: 11, color: _paletteOf(context).muted),
          ),
        ),
      ],
    );
  }
}

class _StudyQuizOption extends StatelessWidget {
  const _StudyQuizOption({
    required this.label,
    required this.text,
    required this.selected,
    required this.wrong,
    required this.onTap,
  });

  final String label;
  final String text;
  final bool selected;
  final bool wrong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tint = wrong ? const Color(0xFFAC713B) : _paletteOf(context).pine;
    return Material(
      color: selected ? tint.withValues(alpha: 0.1) : _paletteOf(context).mist,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: tint,
                  ),
                ),
              ),
              Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
              if (selected)
                Icon(
                  wrong ? Icons.refresh_rounded : Icons.check_circle_rounded,
                  size: 18,
                  color: tint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudyNotes extends StatelessWidget {
  const _StudyNotes({
    required this.record,
    required this.onBack,
    required this.onOpen,
  });

  final StudyRecord record;
  final VoidCallback onBack;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final noted = studyLessons
        .where((lesson) => (record.notes[lesson.id] ?? '').trim().isNotEmpty)
        .toList();
    return _StudyScrollPage(
      title: '学习笔记',
      onBack: onBack,
      children: [
        if (noted.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 24),
            child: Text(
              '还没有学习笔记。阅读课程时，可以随手记下自己的理解。',
              style: TextStyle(
                fontSize: 14,
                height: 24 / 14,
                color: _paletteOf(context).muted,
              ),
            ),
          ),
        for (final lesson in noted)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _StudyPanel(
              onTap: () => onOpen(lesson.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lesson.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      record.notes[lesson.id] ?? '',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: _paletteOf(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _StudyDiscover extends StatelessWidget {
  const _StudyDiscover({required this.onOpen});

  final ValueChanged<String> onOpen;

  static const _tips = [
    ('阅读前列出问题', '写下本课要解决的一个问题，阅读后用自己的语言回答，核对遗漏的概念。'),
    ('用复述检查理解', '不看材料，说明概念含义和一个例子；无法说明的部分回到对应段落复习。'),
    ('课后复习步骤', '查看本课笔记，重做随堂题，再对照讲解检查答案。'),
  ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const PageStorageKey('study-discover'),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const _StudyTitle('发现', '学习方法与课程导读'),
        for (final (index, tip) in _tips.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _StudyPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '学习方法',
                    style: TextStyle(
                      fontSize: 11,
                      color: _paletteOf(context).pine,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 8),
                    child: Text(
                      tip.$1,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    tip.$2,
                    style: TextStyle(
                      fontSize: 14,
                      height: 23 / 14,
                      color: _paletteOf(context).muted,
                    ),
                  ),
                  TextButton(
                    onPressed: () => onOpen(studyCourses[index].id),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    child: const Text('打开相关课程', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 24),
      ],
    ),
  );
}

class _StudyProfile extends StatelessWidget {
  const _StudyProfile({
    required this.record,
    required this.version,
    required this.protected,
    required this.graceMinutes,
    required this.onNotes,
    required this.onGoal,
    required this.onName,
    required this.onGrace,
    required this.onDiagnostics,
  });

  final StudyRecord record;
  final String version;
  final bool protected;
  final int graceMinutes;
  final VoidCallback onNotes;
  final VoidCallback onGoal;
  final VoidCallback onName;
  final VoidCallback onGrace;
  final VoidCallback onDiagnostics;

  String get _graceLabel => '课程保留 $graceMinutes 分钟';

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const PageStorageKey('study-profile'),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const _StudyTitle('我的', '学习记录与个人设置'),
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: _StudyPanel(
            onTap: onName,
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE6F0EB),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    record.nickname.isEmpty
                        ? '青'
                        : String.fromCharCode(record.nickname.runes.first),
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: _paletteOf(context).pine,
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.nickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            '个人学习空间',
                            style: TextStyle(
                              fontSize: 12,
                              color: _paletteOf(context).muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Icon(
                  Icons.edit_rounded,
                  size: 18,
                  color: _paletteOf(context).muted,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            spacing: 9,
            children: [
              Expanded(
                child: _StudyMetric(
                  '${record.seconds.values.fold(0, (total, value) => total + value) ~/ 60}',
                  '累计分钟',
                ),
              ),
              Expanded(
                child: _StudyMetric('${record.completedLessons}', '完成课时'),
              ),
              Expanded(
                child: _StudyMetric(
                  '${record.seconds.values.where((value) => value > 0).length}',
                  '学习天数',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _StudyMenu(
          icon: Icons.edit_note_rounded,
          label: '学习笔记',
          detail: '${record.notes.length} 篇',
          onTap: onNotes,
        ),
        _StudyMenu(
          icon: Icons.flag_rounded,
          label: '每日目标',
          detail: '${record.goalMinutes} 分钟',
          onTap: onGoal,
        ),
        if (protected)
          _StudyMenu(
            icon: Icons.lock_outline_rounded,
            label: '课程保护',
            detail: _graceLabel,
            onTap: onGrace,
          ),
        Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 24),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: onDiagnostics,
            child: Text(
              version.isEmpty ? '青禾学堂' : '青禾学堂 · v$version',
              style: TextStyle(fontSize: 11, color: _paletteOf(context).muted),
            ),
          ),
        ),
      ],
    ),
  );
}

class _StudyScrollPage extends StatelessWidget {
  const _StudyScrollPage({
    required this.title,
    required this.onBack,
    required this.children,
  });

  final String title;
  final VoidCallback onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        color: _paletteOf(context).card,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            IconButton(
              onPressed: onBack,
              tooltip: '返回学习页',
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}

class _StudyTitle extends StatelessWidget {
  const _StudyTitle(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.bold,
          color: _paletteOf(context).ink,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: _paletteOf(context).muted),
        ),
      ),
    ],
  );
}

class _StudyPanel extends StatelessWidget {
  const _StudyPanel({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _paletteOf(context).card,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

class _StudyMetric extends StatelessWidget {
  const _StudyMetric(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      color: _paletteOf(context).card,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: _paletteOf(context).ink,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: _paletteOf(context).muted),
          ),
        ),
      ],
    ),
  );
}

class _StudySection extends StatelessWidget {
  const _StudySection(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              action!,
              style: TextStyle(fontSize: 12, color: _paletteOf(context).pine),
            ),
          ),
      ],
    ),
  );
}

class _StudyCourseCard extends StatelessWidget {
  const _StudyCourseCard({
    required this.course,
    required this.record,
    required this.onClick,
  });

  final StudyCourse course;
  final StudyRecord record;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: _StudyPanel(
      onTap: onClick,
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Color(course.color).withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              course.glyph,
              style: TextStyle(
                fontSize: course.glyph.length > 2 ? 13 : 23,
                fontWeight: FontWeight.bold,
                color: Color(course.color),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course.subject,
                    style: TextStyle(
                      fontSize: 11,
                      color: _paletteOf(context).muted,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      course.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${course.lessons.length} 课时 · 已学 '
                      '${course.lessons.where((lesson) => record.completed.contains(lesson.id)).length} 课时',
                      style: TextStyle(
                        fontSize: 11,
                        color: _paletteOf(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: _paletteOf(context).muted,
          ),
        ],
      ),
    ),
  );
}

class _StudyJoinedCard extends StatelessWidget {
  const _StudyJoinedCard({
    required this.subject,
    required this.title,
    required this.glyph,
    required this.color,
    required this.lessons,
    required this.onClick,
  });

  final String subject;
  final String title;
  final String glyph;
  final int color;
  final int lessons;
  final VoidCallback onClick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: _StudyPanel(
      onTap: onClick,
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Color(color).withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              glyph,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: Color(color),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject,
                    style: TextStyle(
                      fontSize: 11,
                      color: _paletteOf(context).muted,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '$lessons 课时 · 已学 0 课时',
                      style: TextStyle(
                        fontSize: 11,
                        color: _paletteOf(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: _paletteOf(context).muted,
          ),
        ],
      ),
    ),
  );
}

class _StudyMenu extends StatelessWidget {
  const _StudyMenu({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: _paletteOf(context).card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 21, color: _paletteOf(context).pine),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(label, style: const TextStyle(fontSize: 14)),
                ),
              ),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  color: _paletteOf(context).muted,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: 3),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: _paletteOf(context).muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StudyGateDialog extends StatefulWidget {
  const _StudyGateDialog({required this.storeOf});

  final LocalStore? Function() storeOf;

  @override
  State<_StudyGateDialog> createState() => _StudyGateDialogState();
}

class _StudyGateDialogState extends State<_StudyGateDialog> {
  final _code = TextEditingController();
  late final _session = GateSession(
    gate: StudyGate.shared,
    storeOf: widget.storeOf,
  );
  var _error = false;
  var _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _code.text.isEmpty) return;
    final input = _code.text;
    setState(() {
      _busy = true;
      _error = false;
    });
    final ok = await _session.submit(input);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    _code.clear();
    setState(() {
      _busy = false;
      _error = true;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('加入新课程'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(128)],
          onChanged: (_) => setState(() => _error = false),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: '课程码',
            isDense: true,
            errorText: _error ? '未找到此课程，请核对课程码。' : null,
            errorStyle: const TextStyle(fontSize: 12),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: _busy || _code.text.isEmpty ? null : _submit,
        child: Text(_busy ? '正在验证' : '加入'),
      ),
    ],
  );
}

class _StudyGraceDialog extends StatelessWidget {
  const _StudyGraceDialog({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('课程保护'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            '加密课程加入后只在设定时间内保留；离开应用会重新计时，关闭应用后需要重新加入。',
            style: TextStyle(fontSize: 12, color: _paletteOf(context).muted),
          ),
        ),
        for (final minutes in StudyGate.graceChoices)
          InkWell(
            onTap: () => Navigator.pop(context, minutes),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    current == minutes
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 22,
                    color: _paletteOf(context).pine,
                  ),
                  const SizedBox(width: 10),
                  Text('$minutes 分钟内有效', style: const TextStyle(fontSize: 15)),
                ],
              ),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  );
}

class _StudyGoalDialog extends StatelessWidget {
  const _StudyGoalDialog({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('每日学习目标'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final minutes in const [10, 15, 30])
          InkWell(
            onTap: () => Navigator.pop(context, minutes),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    current == minutes
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 22,
                    color: _paletteOf(context).pine,
                  ),
                  const SizedBox(width: 10),
                  Text('每天 $minutes 分钟', style: const TextStyle(fontSize: 15)),
                ],
              ),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  );
}

class _StudyNicknameDialog extends StatefulWidget {
  const _StudyNicknameDialog({required this.current});

  final String current;

  @override
  State<_StudyNicknameDialog> createState() => _StudyNicknameDialogState();
}

class _StudyNicknameDialogState extends State<_StudyNicknameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('修改昵称'),
    content: TextField(
      controller: _name,
      autofocus: true,
      inputFormatters: [LengthLimitingTextInputFormatter(24)],
      decoration: const InputDecoration(
        labelText: '昵称',
        border: OutlineInputBorder(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: () {
          final name = _name.text.trim();
          Navigator.pop(context, name.isEmpty ? '青禾同学' : name);
        },
        child: const Text('保存'),
      ),
    ],
  );
}
