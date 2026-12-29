import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'study_plan.dart';

const _native = MethodChannel('com.lockedin/native');

const _ink = Color(0xFF080D18);
const _panel = Color(0xFF111B2B);
const _panel2 = Color(0xFF18263A);
const _line = Color(0xFF293A50);
const _mint = Color(0xFF5CF2C5);
const _cyan = Color(0xFF55D7FF);
const _purple = Color(0xFFB48CFF);
const _lime = Color(0xFFCBF56B);
const _orange = Color(0xFFFFB66E);
const _pink = Color(0xFFFF8ED1);
const _white = Color(0xFFF3F7FF);
const _muted = Color(0xFF9BAFC6);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: const LockedInApp(),
    ),
  );
}

class LockedInApp extends StatefulWidget {
  const LockedInApp({super.key});

  @override
  State<LockedInApp> createState() => _LockedInAppState();
}

class _LockedInAppState extends State<LockedInApp> with WidgetsBindingObserver {
  Map<String, dynamic> _data = {};
  List<dynamic> _lessons = [];
  Map<String, dynamic> _resources = {};
  bool _loading = true;
  int _tab = 0;
  bool _celebrating = false;
  Timer? _ticker;
  Map<String, dynamic> _alarmStatus = {
    'exact': false,
    'notifications': false,
    'fullScreen': false
  };
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _native.setMethodCallHandler((call) async {
      if (call.method == 'startNow') {
        await _native
            .invokeMethod('acknowledgeLaunchAction')
            .catchError((_) => false);
        if (!mounted) return;
        setState(() => _tab = 2);
        _startTimer(forceLearn: true);
      }
    });
    _boot();
  }

  Future<void> _boot() async {
    try {
      final curriculum =
          jsonDecode(await rootBundle.loadString('assets/curriculum.json'))
              as Map<String, dynamic>;
      _lessons = List<dynamic>.from(curriculum['lessons'] as List);
      _resources = Map<String, dynamic>.from(curriculum['resources'] as Map);
      final raw = await _native.invokeMethod<String>('loadState');
      if (raw != null && raw.isNotEmpty) {
        final parsed = jsonDecode(raw);
        if (parsed is Map) _data = Map<String, dynamic>.from(parsed);
      }
      _data.putIfAbsent('onboarded', () => false);
      _data.putIfAbsent('minutesPerDay', () => 45);
      _data.putIfAbsent('days', () => [1, 2, 3, 4, 5]);
      _data.putIfAbsent('hour', () => 18);
      _data.putIfAbsent('minute', () => 30);
      _data.putIfAbsent('skill', () => 'new');
      _data.putIfAbsent('remindersEnabled', () => true);
      _data.putIfAbsent('completed', () => <int>[]);
      _data.putIfAbsent('completionDates', () => <String, String>{});
      _data.putIfAbsent('xp', () => 0);
      _data.putIfAbsent('learnMinutes', () => 25);
      _data.putIfAbsent('breakMinutes', () => 5);
      _data.putIfAbsent('timerMode', () => 'LEARN');
      _data.putIfAbsent('timerRemaining', () => 1500);
      _data.putIfAbsent('timerEndsAt', () => 0);
      _data.putIfAbsent('timerRunning', () => false);
      await _refreshAlarmStatus();
      if (mounted) setState(() => _loading = false);
      _syncTimerFromSaved();
      // AlarmManager keeps scheduled alarms across process death. Do not rebuild
      // the schedule on every cold launch: doing so would cancel an active snooze.
      // First-run setup and explicit profile edits configure the schedule. Boot/time
      // broadcasts are handled by the native BootReceiver.
      final launch = await _native
          .invokeMethod<bool>('consumeLaunchAction')
          .catchError((_) => false);
      if (launch == true && mounted) {
        setState(() => _tab = 2);
        _startTimer(forceLearn: true);
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _showSnack('Could not load the study plan: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final previousStatus = Map<String, dynamic>.from(_alarmStatus);
      _refreshAlarmStatus().then((_) {
        if (!mounted || !_isOnboarded) return;
        final permissionChanged = previousStatus['exact'] !=
                _alarmStatus['exact'] ||
            previousStatus['notifications'] != _alarmStatus['notifications'] ||
            previousStatus['fullScreen'] != _alarmStatus['fullScreen'];
        // Do not reconfigure on every resume: doing so cancels a pending snooze.
        if (permissionChanged) _configureAlarm();
      });
      _syncTimerFromSaved();
    }
  }

  bool get _isOnboarded => _data['onboarded'] == true;
  int get _minutesPerDay => (_data['minutesPerDay'] as num?)?.toInt() ?? 45;
  int get _learnMinutes => (_data['learnMinutes'] as num?)?.toInt() ?? 25;
  int get _breakMinutes => (_data['breakMinutes'] as num?)?.toInt() ?? 5;
  String get _timerMode => (_data['timerMode'] as String?) ?? 'LEARN';
  bool get _timerRunning => _data['timerRunning'] == true;
  int get _remainingSeconds {
    if (_timerRunning) {
      final end = (_data['timerEndsAt'] as num?)?.toInt() ?? 0;
      if (end > 0)
        return math
            .max(0,
                ((end - DateTime.now().millisecondsSinceEpoch) / 1000).ceil())
            .toInt();
    }
    return (_data['timerRemaining'] as num?)?.toInt() ?? _learnMinutes * 60;
  }

  List<int> get _completed =>
      List<int>.from((_data['completed'] as List?) ?? const []);
  Set<int> get _completedSet => _completed.toSet();
  Map<String, String> get _completionDates {
    final raw = _data['completionDates'];
    if (raw is Map)
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    return {};
  }

  int get _xp => (_data['xp'] as num?)?.toInt() ?? 0;

  Map<String, dynamic>? get _currentLesson {
    for (final item in _lessons) {
      final lesson = Map<String, dynamic>.from(item as Map);
      if (!_completedSet.contains((lesson['index'] as num).toInt()))
        return lesson;
    }
    return null;
  }

  int get _currentDay =>
      _currentLesson == null ? 180 : ((_currentLesson!['day'] as num).toInt());
  int get _streak {
    final dates = _completionDates.values.toSet();
    if (dates.isEmpty) return 0;
    final plannedDays =
        Set<int>.from((_data['days'] as List?) ?? const [1, 2, 3, 4, 5]);
    var cursor = DateTime.now();
    if (plannedDays.contains(cursor.weekday) &&
        !dates.contains(_dateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (true) {
      if (plannedDays.contains(cursor.weekday)) {
        if (!dates.contains(_dateKey(cursor))) break;
        count++;
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _persist() async {
    try {
      await _native.invokeMethod('saveState', {'state': jsonEncode(_data)});
    } catch (_) {
      // Local state remains in memory; the native Android channel persists it on supported devices.
    }
  }

  void _update(Map<String, dynamic> changes) {
    setState(() => _data.addAll(changes));
    _persist();
  }

  Future<void> _refreshAlarmStatus() async {
    try {
      final value =
          await _native.invokeMapMethod<String, dynamic>('alarmStatus');
      if (value != null && mounted)
        setState(() => _alarmStatus = Map<String, dynamic>.from(value));
    } catch (_) {}
  }

  Future<void> _configureAlarm() async {
    if (!_isOnboarded) return;
    try {
      await _native.invokeMethod('configureAlarm', {
        'enabled': _data['remindersEnabled'] == true,
        'days': List<int>.from((_data['days'] as List?) ?? const []),
        'hour': (_data['hour'] as num?)?.toInt() ?? 18,
        'minute': (_data['minute'] as num?)?.toInt() ?? 30,
      });
    } catch (_) {}
  }

  Future<void> _enablePermissions() async {
    try {
      await _refreshAlarmStatus();
      if (_alarmStatus['notifications'] != true) {
        await _native.invokeMethod('requestNotificationPermission');
        _showSnack(
            'Allow notifications in the Android prompt, then return here to continue setup.');
        return;
      }
      if (_alarmStatus['exact'] != true) {
        await _native.invokeMethod('requestExactAlarmPermission');
        _showSnack('Enable Alarms & reminders for LockedIn, then return here.');
        return;
      }
      if (_alarmStatus['fullScreen'] != true) {
        await _native.invokeMethod('requestFullScreenPermission');
        _showSnack(
            'Allow full-screen alarm display if Android offers it, then return here.');
        return;
      }
      await _configureAlarm();
      _showSnack(
          'Alarm permissions look ready. Use Test Alarm to check your phone.');
    } catch (e) {
      _showSnack('Permission screen could not be opened: $e');
    }
  }

  Future<void> _testAlarm() async {
    try {
      await _native.invokeMethod('testAlarm');
      _showSnack(
          'Test alarm scheduled for about 10 seconds from now. Lock your phone to test it.');
    } catch (e) {
      _showSnack('Could not schedule the test alarm: $e');
    }
  }

  Future<void> _openUrl(String url) async {
    try {
      await _native.invokeMethod('openUrl', {'url': url});
    } catch (e) {
      _showSnack('Could not open that link: $e');
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(message), behavior: SnackBarBehavior.floating));
  }

  void _saveSetup(Map<String, dynamic> values) {
    _update(values);
    _configureAlarm();
  }

  Future<void> _showPermissionIntro() async {
    if (!mounted) return;
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    await showDialog<void>(
      context: ctx,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Turn on your study alarm?'),
        content: const Text(
            'LockedIn uses local Android alarms and notifications. Allow notifications and exact-alarm access so your reminder can ring close to the time you chose, even when the app is closed. Android may still apply device-specific battery or Do Not Disturb rules.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Later')),
          FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _enablePermissions();
              },
              child: const Text('Enable reminders')),
        ],
      ),
    );
  }

  Future<void> _openMission(Map<String, dynamic> lesson) async {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => MissionSheet(
        lesson: lesson,
        onOpenResource: () => _openUrl(lesson['resourceUrl'] as String),
        onStartFocus: () {
          Navigator.pop(sheetContext);
          setState(() => _tab = 2);
          _startTimer(forceLearn: true);
        },
        onQuiz: () {
          Navigator.pop(sheetContext);
          _openQuiz(lesson);
        },
      ),
    );
  }

  Future<void> _openQuiz(Map<String, dynamic> lesson) async {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    int? selected;
    bool answeredWrong = false;
    final result = await showDialog<bool>(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          backgroundColor: _panel,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(children: [
            const Icon(Icons.quiz_rounded, color: _lime),
            const SizedBox(width: 10),
            Expanded(child: Text('Quick check · Day ${lesson['day']}'))
          ]),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(lesson['quizQuestion'] as String,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        height: 1.35)),
                const SizedBox(height: 14),
                ...List<Widget>.generate((lesson['choices'] as List).length,
                    (i) {
                  final option = (lesson['choices'] as List)[i] as String;
                  final chosen = selected == i;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => refresh(() {
                        selected = i;
                        answeredWrong = false;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: chosen ? _mint.withOpacity(.12) : _panel2,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: chosen ? _mint : _line,
                              width: chosen ? 1.5 : 1),
                        ),
                        child: Row(children: [
                          Icon(
                              chosen
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: chosen ? _mint : _muted),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Text(option,
                                  style: const TextStyle(
                                      fontSize: 13.5, height: 1.3))),
                        ]),
                      ),
                    ),
                  );
                }),
                if (answeredWrong)
                  const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Text(
                          'Not quite. Re-read the mission and try again. Your progress is safe.',
                          style: TextStyle(color: _orange, fontSize: 12))),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Come back later')),
            FilledButton(
              onPressed: selected == null
                  ? null
                  : () {
                      if (selected == (lesson['answerIndex'] as num).toInt()) {
                        Navigator.pop(dialogContext, true);
                      } else {
                        refresh(() => answeredWrong = true);
                      }
                    },
              child: const Text('Check answer'),
            ),
          ],
        ),
      ),
    );
    if (result == true) _completeLesson(lesson);
  }

  void _completeLesson(Map<String, dynamic> lesson) {
    final index = (lesson['index'] as num).toInt();
    final completed = _completedSet..add(index);
    final dates = _completionDates;
    dates[index.toString()] = _dateKey(DateTime.now());
    final gain = (lesson['xp'] as num?)?.toInt() ?? 25;
    _update({
      'completed': completed.toList()..sort(),
      'completionDates': dates,
      'xp': _xp + gain
    });
    setState(() => _celebrating = true);
    Future<void>.delayed(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _celebrating = false);
    });
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    showDialog<void>(
      context: ctx,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const ByteMascot(size: 112, mood: 'happy'),
          const SizedBox(height: 12),
          const Text('MISSION CLEARED!',
              style: TextStyle(
                  color: _mint,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2)),
          const SizedBox(height: 8),
          Text('+ $gain XP',
              style: const TextStyle(
                  color: _lime, fontSize: 28, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(lesson['title'] as String,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(color: _white, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
              'Progress saved on this device. Your next lesson is ready when you are.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, height: 1.4)),
        ]),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Nice!'))
        ],
      ),
    );
  }

  void _openStage(int month) {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final stageLessons = _lessons
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((e) => (e['month'] as num).toInt() == month)
        .toList();
    final stage = stageLessons.first;
    final unlocked = month == 1 || _completedSet.length >= (month - 1) * 30;
    showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .78,
          child: Column(children: [
            const SizedBox(height: 14),
            Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                    color: _line, borderRadius: BorderRadius.circular(4))),
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MONTH ${month.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                  color: _mint,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4)),
                          const SizedBox(height: 4),
                          Text(stage['monthTitle'] as String,
                              style: const TextStyle(
                                  fontSize: 21, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 4),
                          Text(stage['monthSubtitle'] as String,
                              style:
                                  const TextStyle(color: _muted, fontSize: 12))
                        ]),
                  ),
                  Icon(unlocked ? Icons.lock_open_rounded : Icons.lock_rounded,
                      color: unlocked ? _mint : _muted, size: 25),
                ])),
            Expanded(
                child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              itemCount: stageLessons.length,
              separatorBuilder: (_, __) => const SizedBox(height: 7),
              itemBuilder: (context, i) {
                final l = stageLessons[i];
                final idx = (l['index'] as num).toInt();
                final done = _completedSet.contains(idx);
                final isCurrent = _currentLesson != null &&
                    idx == (_currentLesson!['index'] as num).toInt();
                final accessible = unlocked && (done || isCurrent);
                return ListTile(
                  enabled: accessible,
                  onTap: accessible
                      ? () {
                          Navigator.pop(sheetContext);
                          if (isCurrent)
                            _openMission(l);
                          else
                            _showSnack('Already cleared: ${l['title']}');
                        }
                      : null,
                  tileColor: _panel2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: isCurrent ? _mint : _line)),
                  leading: CircleAvatar(
                      backgroundColor: done ? _mint.withOpacity(.18) : _ink,
                      child: Icon(
                          done
                              ? Icons.check_rounded
                              : (l['kind'] == 'challenge'
                                  ? Icons.flag_rounded
                                  : Icons.circle_outlined),
                          color: done ? _mint : _muted,
                          size: 18)),
                  title: Text('DAY ${l['day']} · ${l['title']}',
                      style: TextStyle(
                          color: accessible ? _white : _muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      '${l['minutes']} min · ${l['kind'] == 'review' ? 'WEEKLY REVIEW' : l['kind'] == 'challenge' ? 'MONTHLY CHALLENGE' : 'LESSON'}',
                      style: const TextStyle(color: _muted, fontSize: 10)),
                  trailing: Icon(
                      accessible ? Icons.chevron_right : Icons.lock_outline,
                      color: _muted,
                      size: 18),
                );
              },
            )),
          ]),
        ),
      ),
    );
  }

  void _syncTimerFromSaved() {
    if (!_timerRunning) return;
    if (_remainingSeconds <= 0) {
      _advanceTimer();
    } else {
      _ensureTicker();
    }
  }

  void _ensureTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSeconds <= 0) {
        _advanceTimer();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _scheduleFocusNotice(
      int seconds, String title, String body) async {
    try {
      await _native.invokeMethod('scheduleFocusNotification',
          {'seconds': seconds, 'title': title, 'body': body});
    } catch (_) {}
  }

  Future<void> _startTimer({bool forceLearn = false}) async {
    if (forceLearn) {
      _ticker?.cancel();
      await _native.invokeMethod('cancelFocusNotification').catchError((_) {});
      _update({
        'timerMode': 'LEARN',
        'timerRemaining': _learnMinutes * 60,
        'timerEndsAt': 0,
        'timerRunning': false
      });
    }
    final duration = _remainingSeconds > 0
        ? _remainingSeconds
        : (_timerMode == 'BREAK' ? _breakMinutes : _learnMinutes) * 60;
    final end = DateTime.now().millisecondsSinceEpoch + duration * 1000;
    _update(
        {'timerEndsAt': end, 'timerRemaining': duration, 'timerRunning': true});
    final breakBlock = _timerMode == 'BREAK';
    _scheduleFocusNotice(
        duration,
        breakBlock ? 'Break is over' : 'Focus block complete',
        breakBlock
            ? 'Your break is finished. Byte is ready for the next study block.'
            : 'Great focus. Time to take a short break.');
    _ensureTicker();
  }

  Future<void> _pauseTimer() async {
    final remaining = _remainingSeconds;
    _ticker?.cancel();
    await _native.invokeMethod('cancelFocusNotification').catchError((_) {});
    _update(
        {'timerRunning': false, 'timerRemaining': remaining, 'timerEndsAt': 0});
  }

  Future<void> _resetTimer() async {
    _ticker?.cancel();
    await _native.invokeMethod('cancelFocusNotification').catchError((_) {});
    _update({
      'timerMode': 'LEARN',
      'timerRunning': false,
      'timerRemaining': _learnMinutes * 60,
      'timerEndsAt': 0
    });
  }

  Future<void> _advanceTimer() async {
    _ticker?.cancel();
    await _native.invokeMethod('cancelFocusNotification').catchError((_) {});
    if (_timerMode == 'LEARN') {
      final seconds = _breakMinutes * 60;
      _update({
        'timerMode': 'BREAK',
        'timerRunning': true,
        'timerRemaining': seconds,
        'timerEndsAt': DateTime.now().millisecondsSinceEpoch + seconds * 1000
      });
      _scheduleFocusNotice(seconds, 'Break is over',
          'Your break is finished. Byte is ready for the next study block.');
      _ensureTicker();
      _showSnack(
          'Focus block complete. Take your $_breakMinutes-minute break.');
    } else {
      _update({
        'timerMode': 'LEARN',
        'timerRunning': false,
        'timerRemaining': _learnMinutes * 60,
        'timerEndsAt': 0
      });
      _showSnack(
          'Break complete. Start the next focus block when you are ready.');
    }
  }

  Future<void> _skipTimerBlock() async {
    _ticker?.cancel();
    await _native.invokeMethod('cancelFocusNotification').catchError((_) {});
    if (_timerMode == 'LEARN') {
      _update({
        'timerMode': 'BREAK',
        'timerRunning': false,
        'timerRemaining': _breakMinutes * 60,
        'timerEndsAt': 0
      });
    } else {
      _update({
        'timerMode': 'LEARN',
        'timerRunning': false,
        'timerRemaining': _learnMinutes * 60,
        'timerEndsAt': 0
      });
    }
  }

  void _setTab(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return MaterialApp(
          navigatorKey: _navigatorKey,
          theme: _theme(),
          home: const Scaffold(
              backgroundColor: _ink,
              body: Center(child: CircularProgressIndicator(color: _mint))));
    }
    if (!_isOnboarded) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        theme: _theme(),
        home: SetupScreen(
          firstRun: true,
          initial: _data,
          onSave: (values) {
            _saveSetup(
                {...values, 'onboarded': true, 'remindersEnabled': true});
            setState(() {});
            WidgetsBinding.instance
                .addPostFrameCallback((_) => _showPermissionIntro());
          },
        ),
      );
    }
    final current = _currentLesson;
    final allDone = current == null;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: _theme(),
      home: Scaffold(
        backgroundColor: _ink,
        body: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: GridPainter())),
          SafeArea(
            bottom: false,
            child: IndexedStack(
              index: _tab,
              children: [
                TodayScreen(
                  lesson: current,
                  completedCount: _completedSet.length,
                  xp: _xp,
                  streak: _streak,
                  dailyMinutes: _minutesPerDay,
                  allDone: allDone,
                  buddyMessage: _buddyMessage(current),
                  onOpenMission:
                      current == null ? () {} : () => _openMission(current),
                  onQuiz: current == null ? () {} : () => _openQuiz(current),
                  onFocus: () {
                    setState(() => _tab = 2);
                    _startTimer(forceLearn: true);
                  },
                  onMap: () => _setTab(1),
                  studyTime: _timeLabel,
                  studyDays:
                      List<int>.from((_data['days'] as List?) ?? const []),
                ),
                MapScreen(
                  lessons: _lessons,
                  resources: _resources,
                  completed: _completedSet,
                  currentDay: _currentDay,
                  onOpenStage: _openStage,
                  onOpenUrl: _openUrl,
                ),
                FocusScreen(
                  mode: _timerMode,
                  running: _timerRunning,
                  remaining: _remainingSeconds,
                  learnMinutes: _learnMinutes,
                  breakMinutes: _breakMinutes,
                  onStart: () => _startTimer(),
                  onPause: _pauseTimer,
                  onReset: _resetTimer,
                  onSkip: _skipTimerBlock,
                  onLearnChange: (v) => _update({
                    'learnMinutes': v,
                    if (_timerMode == 'LEARN' && !_timerRunning)
                      'timerRemaining': v * 60
                  }),
                  onBreakChange: (v) => _update({
                    'breakMinutes': v,
                    if (_timerMode == 'BREAK' && !_timerRunning)
                      'timerRemaining': v * 60
                  }),
                  buddyMessage: _timerMode == 'BREAK'
                      ? 'Break mode! Stretch, drink some water and rest your eyes. I will nudge you when the break ends.'
                      : 'One focused block at a time. Keep the task small and stay inside your authorized practice lab.',
                ),
                CareersScreen(onExplore: (month) {
                  setState(() => _tab = 1);
                  _openStage(month);
                }),
                ProfileScreen(
                  data: _data,
                  alarmStatus: _alarmStatus,
                  completedCount: _completedSet.length,
                  xp: _xp,
                  streak: _streak,
                  onMinutes: (v) {
                    _update({'minutesPerDay': v});
                  },
                  onToggleDay: (day) {
                    final days =
                        List<int>.from((_data['days'] as List?) ?? const []);
                    if (days.contains(day)) {
                      if (days.length > 1) days.remove(day);
                    } else {
                      days.add(day);
                      days.sort();
                    }
                    _update({'days': days});
                    _configureAlarm();
                  },
                  onTime: (time) {
                    _update({'hour': time.hour, 'minute': time.minute});
                    _configureAlarm();
                  },
                  onSkill: (v) => _update({'skill': v}),
                  onReminders: (v) {
                    _update({'remindersEnabled': v});
                    _configureAlarm();
                  },
                  onEnablePermissions: _enablePermissions,
                  onTestAlarm: _testAlarm,
                  onResetTimer: _resetTimer,
                ),
              ],
            ),
          ),
          if (_celebrating)
            const Positioned.fill(
                child: IgnorePointer(child: CelebrationLayer())),
        ]),
        bottomNavigationBar: NavigationBar(
          backgroundColor: const Color(0xFF0E1726),
          indicatorColor: _mint.withOpacity(.16),
          selectedIndex: _tab,
          onDestinationSelected: _setTab,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.bolt_outlined),
                selectedIcon: Icon(Icons.bolt_rounded, color: _mint),
                label: 'Today'),
            NavigationDestination(
                icon: Icon(Icons.alt_route_rounded),
                selectedIcon: Icon(Icons.alt_route_rounded, color: _mint),
                label: 'Map'),
            NavigationDestination(
                icon: Icon(Icons.timer_outlined),
                selectedIcon: Icon(Icons.timer_rounded, color: _mint),
                label: 'Focus'),
            NavigationDestination(
                icon: Icon(Icons.work_outline_rounded),
                selectedIcon: Icon(Icons.work_rounded, color: _mint),
                label: 'Careers'),
            NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded, color: _mint),
                label: 'Profile'),
          ],
        ),
      ),
    );
  }

  String get _timeLabel {
    final time = TimeOfDay(
        hour: (_data['hour'] as num?)?.toInt() ?? 18,
        minute: (_data['minute'] as num?)?.toInt() ?? 30);
    return time.format(context);
  }

  String _buddyMessage(Map<String, dynamic>? lesson) {
    if (lesson == null)
      return 'You cleared all 180 missions. That is a serious foundation. Keep your portfolio tidy and choose a direction to explore next.';
    final lastDate = _completionDates.values.isEmpty
        ? null
        : _completionDates.values
            .map(DateTime.tryParse)
            .whereType<DateTime>()
            .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final missed = lastDate != null &&
        DateTime.now()
                .difference(
                    DateTime(lastDate.year, lastDate.month, lastDate.day))
                .inDays >
            1;
    if (missed)
      return 'Welcome back. A missed day does not erase anything. Your next unfinished mission is still here—pick up at your own pace.';
    if (_data['skill'] == 'basics' && (lesson['month'] as num).toInt() == 1)
      return 'You marked that you know a few basics. Treat this first stage as a calibration run: explain each idea in your own words, fill any gaps and only move on when it feels solid.';
    if (lesson['kind'] == 'challenge')
      return 'Boss level today! Build something small, write down what you learned and keep every practice step in a lab you are allowed to use.';
    if (lesson['kind'] == 'review')
      return 'Review day! Byte says: close your notes, explain the week in your own words, then check what still feels fuzzy.';
    return 'Hey, learner! Your next mission is ready. Read the goal, use the free resource, practise safely, then pass the quick check to earn XP.';
  }

  ThemeData _theme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _ink,
        colorScheme: const ColorScheme.dark(
            primary: _mint,
            secondary: _cyan,
            surface: _panel,
            onPrimary: _ink,
            onSurface: _white),
        fontFamily: 'Roboto',
        textTheme: const TextTheme(
          headlineLarge: TextStyle(
              color: _white, fontWeight: FontWeight.w900, letterSpacing: -.6),
          headlineMedium: TextStyle(color: _white, fontWeight: FontWeight.w900),
          titleLarge: TextStyle(color: _white, fontWeight: FontWeight.w800),
          titleMedium: TextStyle(color: _white, fontWeight: FontWeight.w700),
          bodyMedium: TextStyle(color: _white, height: 1.4),
          bodySmall: TextStyle(color: _muted, height: 1.35),
        ),
        snackBarTheme: const SnackBarThemeData(
            backgroundColor: _panel2,
            contentTextStyle: TextStyle(color: _white)),
      );
}

class SetupScreen extends StatefulWidget {
  const SetupScreen(
      {super.key,
      required this.firstRun,
      required this.initial,
      required this.onSave});
  final bool firstRun;
  final Map<String, dynamic> initial;
  final ValueChanged<Map<String, dynamic>> onSave;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late int _minutes;
  late Set<int> _days;
  late TimeOfDay _time;
  late String _skill;

  @override
  void initState() {
    super.initState();
    _minutes = (widget.initial['minutesPerDay'] as num?)?.toInt() ?? 45;
    _days = Set<int>.from((widget.initial['days'] as List?) ?? [1, 2, 3, 4, 5]);
    _time = TimeOfDay(
        hour: (widget.initial['hour'] as num?)?.toInt() ?? 18,
        minute: (widget.initial['minute'] as num?)?.toInt() ?? 30);
    _skill = (widget.initial['skill'] as String?) ?? 'new';
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
        context: context,
        initialTime: _time,
        helpText: 'Choose your daily study alarm');
    if (picked != null) setState(() => _time = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ink,
      body: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: GridPainter())),
        SafeArea(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                children: [
              Row(children: [
                const BrandMark(size: 42),
                const SizedBox(width: 10),
                const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('LOCKEDIN',
                          style: TextStyle(
                              color: _white,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                              fontSize: 17)),
                      Text('CYBER STUDY COACH',
                          style: TextStyle(
                              color: _mint,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.8))
                    ])
              ]),
              const SizedBox(height: 25),
              const Center(child: ByteMascot(size: 128, mood: 'happy')),
              const SizedBox(height: 14),
              Text(
                  widget.firstRun
                      ? 'Build a study rhythm\nthat fits real life.'
                      : 'Tune your study\nrhythm.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _white,
                      fontSize: 29,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.7)),
              const SizedBox(height: 9),
              const Text(
                  'No paid courses. No shame for missed days. Just one clear mission at a time.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 13, height: 1.45)),
              const SizedBox(height: 26),
              const SectionEyebrow(
                  number: '01', title: 'HOW MUCH TIME CAN YOU GIVE?'),
              const SizedBox(height: 10),
              Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [15, 30, 45, 60, 90]
                      .map((v) => ChoiceChip(
                          label: Text('$v min / day'),
                          selected: _minutes == v,
                          onSelected: (_) => setState(() => _minutes = v),
                          selectedColor: _mint.withOpacity(.2)))
                      .toList()),
              const SizedBox(height: 24),
              const SectionEyebrow(
                  number: '02', title: 'WHICH DAYS WORK FOR YOU?'),
              const SizedBox(height: 10),
              Wrap(
                  spacing: 7,
                  runSpacing: 8,
                  children: List.generate(7, (i) {
                    const names = [
                      'Mon',
                      'Tue',
                      'Wed',
                      'Thu',
                      'Fri',
                      'Sat',
                      'Sun'
                    ];
                    final day = i + 1;
                    return FilterChip(
                        label: Text(names[i]),
                        selected: _days.contains(day),
                        onSelected: (_) => setState(() {
                              if (_days.contains(day)) {
                                if (_days.length > 1) _days.remove(day);
                              } else {
                                _days.add(day);
                              }
                            }),
                        selectedColor: _cyan.withOpacity(.18));
                  })),
              const SizedBox(height: 24),
              const SectionEyebrow(
                  number: '03', title: 'WHEN SHOULD BYTE REMIND YOU?'),
              const SizedBox(height: 10),
              InkWell(
                  onTap: _pickTime,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: _panel,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _line)),
                      child: Row(children: [
                        const Icon(Icons.alarm_rounded, color: _mint, size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Daily reminder',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w800)),
                              Text('Your phone will ring on selected days',
                                  style: TextStyle(color: _muted, fontSize: 11))
                            ])),
                        Text(_time.format(context),
                            style: const TextStyle(
                                color: _mint,
                                fontWeight: FontWeight.w900,
                                fontSize: 20)),
                        const Icon(Icons.chevron_right, color: _muted)
                      ]))),
              const SizedBox(height: 24),
              const SectionEyebrow(
                  number: '04', title: 'WHERE ARE YOU STARTING?'),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: SkillChoice(
                        selected: _skill == 'new',
                        icon: Icons.spa_rounded,
                        title: 'Brand new',
                        subtitle: 'Start at zero',
                        onTap: () => setState(() => _skill = 'new'))),
                const SizedBox(width: 10),
                Expanded(
                    child: SkillChoice(
                        selected: _skill == 'basics',
                        icon: Icons.terminal_rounded,
                        title: 'Some basics',
                        subtitle: 'Know a little already',
                        onTap: () => setState(() => _skill = 'basics'))),
              ]),
              const SizedBox(height: 24),
              Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: _purple.withOpacity(.09),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _purple.withOpacity(.3))),
                  child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.favorite_rounded, color: _pink, size: 19),
                        SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                'Your plan is flexible. If you miss a day, LockedIn keeps the next unfinished mission waiting. No streak punishment and no lost progress.',
                                style: TextStyle(
                                    color: _white, fontSize: 12, height: 1.45)))
                      ])),
              const SizedBox(height: 20),
              FilledButton.icon(
                  onPressed: _days.isEmpty
                      ? null
                      : () => widget.onSave({
                            'minutesPerDay': _minutes,
                            'days': _days.toList()..sort(),
                            'hour': _time.hour,
                            'minute': _time.minute,
                            'skill': _skill,
                            'remindersEnabled': true
                          }),
                  icon: const Icon(Icons.rocket_launch_rounded),
                  label: Text(widget.firstRun
                      ? 'BUILD MY STUDY PLAN'
                      : 'SAVE MY SCHEDULE'),
                  style: FilledButton.styleFrom(
                      backgroundColor: _mint,
                      foregroundColor: _ink,
                      padding: const EdgeInsets.symmetric(vertical: 17),
                      textStyle: const TextStyle(
                          fontWeight: FontWeight.w900, letterSpacing: .5))),
              const SizedBox(height: 10),
              const Text(
                  'All progress stays on this device. LockedIn does not need an account or paid AI service.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 10)),
            ])),
      ]),
    );
  }
}

class SkillChoice extends StatelessWidget {
  const SkillChoice(
      {super.key,
      required this.selected,
      required this.icon,
      required this.title,
      required this.subtitle,
      required this.onTap});
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
              color: selected ? _mint.withOpacity(.12) : _panel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: selected ? _mint : _line, width: selected ? 1.5 : 1)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: selected ? _mint : _muted),
            const SizedBox(height: 9),
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: _white)),
            Text(subtitle, style: const TextStyle(color: _muted, fontSize: 10))
          ])));
}

class TodayScreen extends StatelessWidget {
  const TodayScreen(
      {super.key,
      required this.lesson,
      required this.completedCount,
      required this.xp,
      required this.streak,
      required this.dailyMinutes,
      required this.allDone,
      required this.buddyMessage,
      required this.onOpenMission,
      required this.onQuiz,
      required this.onFocus,
      required this.onMap,
      required this.studyTime,
      required this.studyDays});
  final Map<String, dynamic>? lesson;
  final int completedCount, xp, streak, dailyMinutes;
  final bool allDone;
  final String buddyMessage;
  final VoidCallback onOpenMission, onQuiz, onFocus, onMap;
  final String studyTime;
  final List<int> studyDays;

  @override
  Widget build(BuildContext context) {
    final progress = completedCount / 180;
    final day = lesson == null ? 180 : (lesson!['day'] as num).toInt();
    return CustomScrollView(slivers: [
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          sliver: SliverList(
              delegate: SliverChildListDelegate([
            Row(children: [
              const BrandMark(size: 38),
              const SizedBox(width: 10),
              const Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('LOCKEDIN',
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.7,
                            fontSize: 15)),
                    Text('CYBER STUDY HQ',
                        style: TextStyle(
                            color: _mint,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.8))
                  ])),
              const Icon(Icons.wifi_tethering_rounded, color: _mint, size: 17),
              const SizedBox(width: 5),
              const Text('LOCAL MODE',
                  style: TextStyle(
                      color: _muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1))
            ]),
            const SizedBox(height: 22),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(_greeting(),
                        style: const TextStyle(color: _muted, fontSize: 12)),
                    const SizedBox(height: 3),
                    Text(allDone ? 'YOU DID IT.' : 'Ready to lock in?',
                        style: const TextStyle(
                            fontSize: 27,
                            color: _white,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -.7)),
                    const SizedBox(height: 4),
                    Text(
                        allDone
                            ? '180 missions completed.'
                            : 'Day $day of 180 · Your next mission awaits.',
                        style: const TextStyle(color: _muted, fontSize: 11))
                  ])),
              ByteMascot(
                  size: 82,
                  mood: allDone
                      ? 'happy'
                      : lesson?['kind'] == 'challenge'
                          ? 'focus'
                          : 'hello')
            ]),
            const SizedBox(height: 14),
            Row(children: [
              StatPill(icon: Icons.bolt_rounded, value: '$xp XP', tint: _lime),
              const SizedBox(width: 8),
              StatPill(
                  icon: Icons.local_fire_department_rounded,
                  value: '$streak day streak',
                  tint: _orange),
              const SizedBox(width: 8),
              StatPill(
                  icon: Icons.check_circle_rounded,
                  value: '$completedCount/180',
                  tint: _mint)
            ]),
            const SizedBox(height: 15),
            NeonPanel(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Text('YOUR SIX-MONTH RUN',
                            style: TextStyle(
                                color: _muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.3)),
                        const Spacer(),
                        Text('${(progress * 100).round()}%',
                            style: const TextStyle(
                                color: _mint,
                                fontSize: 18,
                                fontWeight: FontWeight.w900))
                      ]),
                      const SizedBox(height: 10),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 9,
                              backgroundColor: _line,
                              color: _mint)),
                      const SizedBox(height: 8),
                      Text(
                          '${180 - completedCount} missions left · XP and badges are saved locally',
                          style: const TextStyle(color: _muted, fontSize: 10))
                    ])),
            const SizedBox(height: 14),
            BuddyBubble(
                message: buddyMessage,
                mood: allDone
                    ? 'happy'
                    : lesson?['kind'] == 'review'
                        ? 'thinking'
                        : 'hello'),
            const SizedBox(height: 14),
            DailyPlanCard(totalMinutes: dailyMinutes),
            const SizedBox(height: 16),
            if (lesson != null)
              MissionCard(
                  lesson: lesson!,
                  onOpen: onOpenMission,
                  onQuiz: onQuiz,
                  onFocus: onFocus),
            if (allDone)
              NeonPanel(
                  child: Column(children: [
                const Icon(Icons.emoji_events_rounded, color: _lime, size: 42),
                const SizedBox(height: 8),
                const Text('ALL SIX STAGES CLEARED',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: _mint)),
                const Text('Explore careers and keep building your portfolio.',
                    style: TextStyle(color: _muted, fontSize: 12)),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: onMap, child: const Text('REVISIT THE MAP'))
              ])),
            const SizedBox(height: 16),
            BadgeCabinet(completedCount: completedCount),
            const SizedBox(height: 16),
            NeonPanel(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.calendar_month_rounded, color: _cyan),
                        const SizedBox(width: 8),
                        const Text('YOUR WEEKLY RHYTHM',
                            style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                letterSpacing: .8)),
                        const Spacer(),
                        Text('$dailyMinutes min/day',
                            style: const TextStyle(
                                color: _cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.w800))
                      ]),
                      const SizedBox(height: 13),
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(7, (i) {
                            const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                            final active = studyDays.contains(i + 1);
                            return Column(children: [
                              Container(
                                  width: 31,
                                  height: 31,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: active
                                          ? _mint.withOpacity(.18)
                                          : _panel2,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: active ? _mint : _line)),
                                  child: Text(labels[i],
                                      style: TextStyle(
                                          color: active ? _mint : _muted,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900))),
                              const SizedBox(height: 5),
                              if (active)
                                Container(
                                    width: 4,
                                    height: 4,
                                    decoration: const BoxDecoration(
                                        color: _mint, shape: BoxShape.circle))
                              else
                                const SizedBox(height: 4)
                            ]);
                          })),
                      const SizedBox(height: 10),
                      Text(
                          'Reminder target · $studyTime · Missed missions stay queued for your next study day.',
                          style: const TextStyle(color: _muted, fontSize: 10))
                    ])),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                  child: _QuickAction(
                      icon: Icons.map_rounded,
                      title: 'Explore map',
                      color: _purple,
                      onTap: onMap)),
              const SizedBox(width: 10),
              Expanded(
                  child: _QuickAction(
                      icon: Icons.timer_rounded,
                      title: 'Focus timer',
                      color: _cyan,
                      onTap: onFocus))
            ]),
          ])))
    ]);
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'GOOD MORNING, LEARNER';
    if (hour < 18) return 'GOOD AFTERNOON, LEARNER';
    return 'GOOD EVENING, LEARNER';
  }
}

class DailyPlanCard extends StatelessWidget {
  const DailyPlanCard({super.key, required this.totalMinutes});
  final int totalMinutes;

  @override
  Widget build(BuildContext context) {
    final plan = StudyPlan.forDailyMinutes(totalMinutes);
    final parts = [
      ('Learn', plan.learnMinutes, _mint, Icons.menu_book_rounded),
      ('Break', plan.breakMinutes, _purple, Icons.coffee_rounded),
      ('Practice', plan.practiceMinutes, _cyan, Icons.build_circle_outlined),
      ('Recap', plan.recapMinutes, _lime, Icons.check_circle_outline_rounded),
    ];
    return NeonPanel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.view_timeline_rounded, color: _cyan, size: 18),
            const SizedBox(width: 7),
            const Text('TODAY’S STUDY MIX',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                    letterSpacing: 1)),
            const Spacer(),
            Text('${plan.totalMinutes} min total',
                style: const TextStyle(
                    color: _cyan, fontSize: 10, fontWeight: FontWeight.w900))
          ]),
          const SizedBox(height: 12),
          Row(
              children: parts
                  .map((p) => Expanded(
                      child: Container(
                          height: 7,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                              color: p.$3,
                              borderRadius: BorderRadius.circular(5)))))
                  .toList()),
          const SizedBox(height: 12),
          Wrap(
              spacing: 12,
              runSpacing: 9,
              children: parts
                  .map((p) => SizedBox(
                      width: 133,
                      child: Row(children: [
                        Icon(p.$4, color: p.$3, size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                            child: Text(p.$1,
                                style: const TextStyle(
                                    color: _white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800))),
                        Text('${p.$2}m',
                            style: TextStyle(
                                color: p.$3,
                                fontSize: 10,
                                fontWeight: FontWeight.w900))
                      ])))
                  .toList()),
          const SizedBox(height: 8),
          const Text(
              'This mix recalculates when you change your daily time in Profile. If a mission estimate is longer than today’s budget, do one block at a time and keep the same mission queued until you finish it.',
              style: TextStyle(color: _muted, fontSize: 10, height: 1.4)),
        ]));
  }
}

class BadgeCabinet extends StatelessWidget {
  const BadgeCabinet({super.key, required this.completedCount});
  final int completedCount;
  static const badges = [
    ('First spark', 1, Icons.bolt_rounded, _mint),
    ('Week builder', 7, Icons.local_fire_department_rounded, _orange),
    ('Map explorer', 30, Icons.map_rounded, _cyan),
    ('Deep learner', 90, Icons.auto_awesome_rounded, _purple),
    ('Cyber grad', 180, Icons.workspace_premium_rounded, _lime),
  ];
  @override
  Widget build(BuildContext context) => NeonPanel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.military_tech_rounded, color: _lime),
          const SizedBox(width: 8),
          const Text('BADGE CABINET',
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 11,
                  letterSpacing: .8)),
          const Spacer(),
          Text(
              '${badges.where((b) => completedCount >= b.$2).length}/${badges.length} unlocked',
              style: const TextStyle(color: _muted, fontSize: 9))
        ]),
        const SizedBox(height: 12),
        Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: badges.map((b) {
              final unlocked = completedCount >= b.$2;
              return Expanded(
                  child: Column(children: [
                Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: unlocked ? b.$4.withOpacity(.16) : _panel2,
                        border: Border.all(color: unlocked ? b.$4 : _line)),
                    child: Icon(unlocked ? b.$3 : Icons.lock_outline_rounded,
                        color: unlocked ? b.$4 : _muted, size: 19)),
                const SizedBox(height: 5),
                Text(b.$1,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                        color: unlocked ? _white : _muted,
                        fontSize: 8,
                        fontWeight: FontWeight.w800))
              ]));
            }).toList()),
      ]));
}

class MissionCard extends StatelessWidget {
  const MissionCard(
      {super.key,
      required this.lesson,
      required this.onOpen,
      required this.onQuiz,
      required this.onFocus});
  final Map<String, dynamic> lesson;
  final VoidCallback onOpen, onQuiz, onFocus;
  @override
  Widget build(BuildContext context) {
    final kind = lesson['kind'] as String;
    final color = kind == 'challenge'
        ? _orange
        : kind == 'review'
            ? _purple
            : _mint;
    return Container(
      decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF14273A), Color(0xFF101A2B)]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: color.withOpacity(.55)),
          boxShadow: [
            BoxShadow(
                color: color.withOpacity(.08), blurRadius: 20, spreadRadius: 1)
          ]),
      padding: const EdgeInsets.all(17),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                  color: color.withOpacity(.14),
                  borderRadius: BorderRadius.circular(9)),
              child: Text(
                  kind == 'challenge'
                      ? 'MONTHLY BOSS'
                      : kind == 'review'
                          ? 'WEEKLY CHECKPOINT'
                          : 'TODAY’S MISSION',
                  style: TextStyle(
                      color: color,
                      fontSize: 9,
                      letterSpacing: .9,
                      fontWeight: FontWeight.w900))),
          const Spacer(),
          Text('${lesson['minutes']} MIN',
              style: const TextStyle(
                  color: _muted, fontSize: 10, fontWeight: FontWeight.w900)),
          const SizedBox(width: 6),
          const Icon(Icons.schedule_rounded, color: _muted, size: 14)
        ]),
        const SizedBox(height: 13),
        Text('DAY ${lesson['day']} · MONTH ${lesson['month']}',
            style: const TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1)),
        const SizedBox(height: 5),
        Text(lesson['title'] as String,
            style: const TextStyle(
                color: _white,
                fontSize: 21,
                height: 1.13,
                fontWeight: FontWeight.w900)),
        const SizedBox(height: 9),
        Text(lesson['task'] as String,
            style:
                const TextStyle(color: _muted, fontSize: 12.5, height: 1.45)),
        const SizedBox(height: 13),
        Row(children: [
          const Icon(Icons.menu_book_rounded, color: _cyan, size: 16),
          const SizedBox(width: 7),
          Expanded(
              child: Text(lesson['resourceName'] as String,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: _cyan, fontSize: 11, fontWeight: FontWeight.w800)))
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: FilledButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('OPEN MISSION'),
                  style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: _ink,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      textStyle: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 11)))),
          const SizedBox(width: 8),
          IconButton.filledTonal(
              onPressed: onQuiz,
              tooltip: 'Take the quiz',
              icon: const Icon(Icons.quiz_rounded),
              style: IconButton.styleFrom(
                  backgroundColor: _panel2,
                  foregroundColor: _white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13))))
        ]),
        const SizedBox(height: 6),
        SizedBox(
            width: double.infinity,
            child: TextButton.icon(
                onPressed: onFocus,
                icon: const Icon(Icons.timer_rounded, size: 16),
                label: const Text('Start a focus session'),
                style: TextButton.styleFrom(foregroundColor: _muted))),
      ]),
    );
  }
}

class MissionSheet extends StatelessWidget {
  const MissionSheet(
      {super.key,
      required this.lesson,
      required this.onOpenResource,
      required this.onStartFocus,
      required this.onQuiz});
  final Map<String, dynamic> lesson;
  final VoidCallback onOpenResource, onStartFocus, onQuiz;
  @override
  Widget build(BuildContext context) => SafeArea(
      child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const ByteMascot(size: 52, mood: 'focus'),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('MISSION ${lesson['day'].toString().padLeft(3, '0')}',
                        style: const TextStyle(
                            color: _mint,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.4,
                            fontSize: 10)),
                    Text(lesson['title'] as String,
                        style: const TextStyle(
                            color: _white,
                            fontSize: 21,
                            height: 1.1,
                            fontWeight: FontWeight.w900))
                  ]))
            ]),
            const SizedBox(height: 16),
            const SectionEyebrow(number: '01', title: 'YOUR TASK'),
            const SizedBox(height: 8),
            Text(lesson['task'] as String,
                style:
                    const TextStyle(color: _white, fontSize: 14, height: 1.5)),
            const SizedBox(height: 16),
            const SectionEyebrow(number: '02', title: 'FREE RESOURCE'),
            const SizedBox(height: 8),
            NeonPanel(
                padding: const EdgeInsets.all(13),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.open_in_new_rounded,
                            color: _cyan, size: 17),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(lesson['resourceName'] as String,
                                style: const TextStyle(
                                    color: _cyan, fontWeight: FontWeight.w900)))
                      ]),
                      const SizedBox(height: 7),
                      Text(lesson['resourceNote'] as String,
                          style: const TextStyle(
                              color: _muted, fontSize: 11, height: 1.4)),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                          onPressed: onOpenResource,
                          icon: const Icon(Icons.launch_rounded, size: 16),
                          label: const Text('OPEN FREE RESOURCE'))
                    ])),
            const SizedBox(height: 16),
            const SectionEyebrow(number: '03', title: 'TIME BOX'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: _MiniFact(
                      icon: Icons.hourglass_bottom_rounded,
                      title: '${lesson['minutes']} minutes',
                      subtitle: 'Estimated task time')),
              Expanded(
                  child: _MiniFact(
                      icon: Icons.star_rounded,
                      title: '+${lesson['xp']} XP',
                      subtitle: 'Earned after quiz'))
            ]),
            const SizedBox(height: 16),
            Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: _orange.withOpacity(.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _orange.withOpacity(.3))),
                child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.shield_rounded, color: _orange, size: 18),
                      SizedBox(width: 9),
                      Expanded(
                          child: Text(
                              'Practice only inside the named learning platform, a lab assigned to you, or a system you own or have explicit written permission to test.',
                              style: TextStyle(
                                  color: _white, fontSize: 11, height: 1.45)))
                    ])),
            const SizedBox(height: 18),
            SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                    onPressed: onStartFocus,
                    icon: const Icon(Icons.timer_rounded),
                    label: const Text('START FOCUS SESSION'),
                    style: FilledButton.styleFrom(
                        backgroundColor: _mint,
                        foregroundColor: _ink,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        textStyle:
                            const TextStyle(fontWeight: FontWeight.w900)))),
            const SizedBox(height: 7),
            SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                    onPressed: onQuiz,
                    icon: const Icon(Icons.quiz_rounded),
                    label: const Text('TAKE THE QUICK QUIZ'))),
          ])));
}

class MapScreen extends StatelessWidget {
  const MapScreen(
      {super.key,
      required this.lessons,
      required this.resources,
      required this.completed,
      required this.currentDay,
      required this.onOpenStage,
      required this.onOpenUrl});
  final List<dynamic> lessons;
  final Map<String, dynamic> resources;
  final Set<int> completed;
  final int currentDay;
  final ValueChanged<int> onOpenStage;
  final ValueChanged<String> onOpenUrl;
  static const accents = [_mint, _cyan, _purple, _lime, _orange, _pink];
  @override
  Widget build(BuildContext context) {
    return CustomScrollView(slivers: [
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          sliver: SliverList(
              delegate: SliverChildListDelegate([
            const PageHeading(
                kicker: 'THE LEARNING LADDER',
                title: 'Level map',
                subtitle:
                    'Six stages · 180 daily missions · one step at a time.'),
            const SizedBox(height: 14),
            for (int month = 1; month <= 6; month++) _stageCard(month),
            const SizedBox(height: 16),
            const SectionEyebrow(number: 'BONUS', title: 'FREE RESOURCE VAULT'),
            const SizedBox(height: 8),
            const Text(
                'Use the links below for extra learning. Some platforms have paid areas, so stick to pages or modules explicitly marked free.',
                style: TextStyle(color: _muted, fontSize: 11, height: 1.45)),
            const SizedBox(height: 10),
            ...resources.entries.map((entry) => _resourceCard(
                entry.key, Map<String, dynamic>.from(entry.value as Map))),
            const SizedBox(height: 12),
            const Text(
                'This ladder is a guide, not a deadline. If you miss a study day, your next unfinished lesson stays at the front.',
                style: TextStyle(color: _muted, fontSize: 11, height: 1.45)),
          ])))
    ]);
  }

  Widget _stageCard(int month) {
    final items = lessons
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((e) => (e['month'] as num).toInt() == month)
        .toList();
    final done = items
        .where((e) => completed.contains((e['index'] as num).toInt()))
        .length;
    final unlocked = month == 1 || completed.length >= (month - 1) * 30;
    final stage = items.first;
    final accent = accents[month - 1];
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: unlocked ? () => onOpenStage(month) : null,
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                  color: unlocked ? _panel : _panel.withOpacity(.55),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: unlocked ? accent.withOpacity(.48) : _line),
                  boxShadow: unlocked
                      ? [
                          BoxShadow(
                              color: accent.withOpacity(.055), blurRadius: 16)
                        ]
                      : []),
              child: Row(children: [
                SizedBox(
                    width: 49,
                    height: 49,
                    child: Stack(alignment: Alignment.center, children: [
                      CircularProgressIndicator(
                          value: done / 30,
                          strokeWidth: 4,
                          backgroundColor: _line,
                          valueColor: AlwaysStoppedAnimation<Color>(accent)),
                      Text(month.toString().padLeft(2, '0'),
                          style: TextStyle(
                              color: unlocked ? accent : _muted,
                              fontWeight: FontWeight.w900,
                              fontSize: 14))
                    ])),
                const SizedBox(width: 13),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          'STAGE $month · ${done == 30 ? 'CLEARED' : unlocked ? 'UNLOCKED' : 'LOCKED'}',
                          style: TextStyle(
                              color: unlocked ? accent : _muted,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1)),
                      const SizedBox(height: 4),
                      Text(stage['monthTitle'] as String,
                          style: TextStyle(
                              color: unlocked ? _white : _muted,
                              fontSize: 15,
                              fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text(stage['monthSubtitle'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: _muted, fontSize: 10, height: 1.35)),
                      const SizedBox(height: 7),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                              value: done / 30,
                              minHeight: 4,
                              backgroundColor: _line,
                              color: accent)),
                      Text('$done / 30 missions',
                          style: const TextStyle(color: _muted, fontSize: 9))
                    ])),
                const SizedBox(width: 6),
                Icon(
                    done == 30
                        ? Icons.check_circle_rounded
                        : unlocked
                            ? Icons.chevron_right_rounded
                            : Icons.lock_rounded,
                    color: done == 30 ? accent : _muted),
              ])),
        ));
  }

  Widget _resourceCard(String key, Map<String, dynamic> item) {
    final name = item['name'] as String;
    final url = item['url'] as String;
    final free = item['free'] as String;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
            color: _panel,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
                onTap: () => onOpenUrl(url),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Row(children: [
                      Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                              color: _cyan.withOpacity(.12),
                              borderRadius: BorderRadius.circular(11)),
                          child: const Icon(Icons.school_rounded,
                              color: _cyan, size: 19)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(name,
                                style: const TextStyle(
                                    color: _white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text(free,
                                style: const TextStyle(
                                    color: _muted, fontSize: 10, height: 1.35))
                          ])),
                      const Icon(Icons.open_in_new_rounded,
                          color: _muted, size: 17)
                    ])))));
  }
}

class FocusScreen extends StatelessWidget {
  const FocusScreen(
      {super.key,
      required this.mode,
      required this.running,
      required this.remaining,
      required this.learnMinutes,
      required this.breakMinutes,
      required this.onStart,
      required this.onPause,
      required this.onReset,
      required this.onSkip,
      required this.onLearnChange,
      required this.onBreakChange,
      required this.buddyMessage});
  final String mode;
  final bool running;
  final int remaining, learnMinutes, breakMinutes;
  final VoidCallback onStart, onPause, onReset, onSkip;
  final ValueChanged<int> onLearnChange, onBreakChange;
  final String buddyMessage;
  @override
  Widget build(BuildContext context) {
    final isBreak = mode == 'BREAK';
    final color = isBreak ? _purple : _mint;
    final maxSeconds = (isBreak ? breakMinutes : learnMinutes) * 60;
    final progress = maxSeconds <= 0
        ? 0.0
        : (remaining / maxSeconds).clamp(0.0, 1.0).toDouble();
    final minutes = (remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (remaining % 60).toString().padLeft(2, '0');
    return CustomScrollView(slivers: [
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          sliver: SliverList(
              delegate: SliverChildListDelegate([
            const PageHeading(
                kicker: 'DEEP WORK ZONE',
                title: 'Focus mode',
                subtitle: 'One block. One task. No pressure to be perfect.'),
            const SizedBox(height: 18),
            NeonPanel(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                child: Column(children: [
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 7),
                      decoration: BoxDecoration(
                          color: color.withOpacity(.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: color.withOpacity(.45))),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                            isBreak ? Icons.coffee_rounded : Icons.bolt_rounded,
                            color: color,
                            size: 16),
                        const SizedBox(width: 6),
                        Text(isBreak ? 'BREAK BLOCK' : 'LEARN BLOCK',
                            style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w900,
                                fontSize: 10,
                                letterSpacing: 1.2))
                      ])),
                  const SizedBox(height: 24),
                  SizedBox(
                      width: 238,
                      height: 238,
                      child: Stack(alignment: Alignment.center, children: [
                        SizedBox.expand(
                            child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 10,
                                strokeCap: StrokeCap.round,
                                backgroundColor: _line,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(color))),
                        Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('$minutes:$seconds',
                                  style: const TextStyle(
                                      color: _white,
                                      fontSize: 49,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -2)),
                              Text(
                                  running
                                      ? 'STAY WITH IT'
                                      : 'READY WHEN YOU ARE',
                                  style: const TextStyle(
                                      color: _muted,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.7))
                            ])
                      ])),
                  const SizedBox(height: 19),
                  Text(
                      isBreak
                          ? 'Give your brain a breather.'
                          : 'Build focus, not burnout.',
                      style: const TextStyle(
                          color: _white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  const Text('Default: 25 min learn · 5 min break',
                      style: TextStyle(color: _muted, fontSize: 11)),
                  const SizedBox(height: 19),
                  Row(children: [
                    Expanded(
                        child: FilledButton.icon(
                            onPressed: running ? onPause : onStart,
                            icon: Icon(running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded),
                            label: Text(running ? 'PAUSE' : 'START'),
                            style: FilledButton.styleFrom(
                                backgroundColor: color,
                                foregroundColor: _ink,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                textStyle: const TextStyle(
                                    fontWeight: FontWeight.w900)))),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                        onPressed: onReset,
                        tooltip: 'Reset timer',
                        icon: const Icon(Icons.refresh_rounded),
                        style: IconButton.styleFrom(
                            backgroundColor: _panel2,
                            foregroundColor: _white,
                            padding: const EdgeInsets.all(14))),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                        onPressed: onSkip,
                        tooltip: 'Skip this block',
                        icon: const Icon(Icons.skip_next_rounded),
                        style: IconButton.styleFrom(
                            backgroundColor: _panel2,
                            foregroundColor: _white,
                            padding: const EdgeInsets.all(14)))
                  ]),
                ])),
            const SizedBox(height: 14),
            BuddyBubble(
                message: buddyMessage, mood: isBreak ? 'sleep' : 'focus'),
            const SizedBox(height: 15),
            const SectionEyebrow(
                number: 'TUNE', title: 'MAKE THE BLOCK FIT YOU'),
            const SizedBox(height: 9),
            _DurationAdjuster(
                title: 'Learn block',
                value: learnMinutes,
                min: 5,
                max: 90,
                tint: _mint,
                onChanged: onLearnChange),
            const SizedBox(height: 8),
            _DurationAdjuster(
                title: 'Break block',
                value: breakMinutes,
                min: 1,
                max: 20,
                tint: _purple,
                onChanged: onBreakChange),
            const SizedBox(height: 13),
            const Text(
                'The focus timer saves its end time. If you close LockedIn, Android can notify you when the block ends; open the app to continue the next block.',
                style: TextStyle(color: _muted, fontSize: 10, height: 1.45)),
          ])))
    ]);
  }
}

class _DurationAdjuster extends StatelessWidget {
  const _DurationAdjuster(
      {required this.title,
      required this.value,
      required this.min,
      required this.max,
      required this.tint,
      required this.onChanged});
  final String title;
  final int value, min, max;
  final Color tint;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => NeonPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('$value minutes',
              style: TextStyle(
                  color: tint, fontSize: 11, fontWeight: FontWeight.w900))
        ])),
        IconButton(
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            color: tint,
            visualDensity: VisualDensity.compact),
        Text('$value',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        IconButton(
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
            color: tint,
            visualDensity: VisualDensity.compact)
      ]));
}

class CareersScreen extends StatelessWidget {
  const CareersScreen({super.key, required this.onExplore});
  final ValueChanged<int> onExplore;
  static const roles = [
    {
      'icon': Icons.monitor_heart_rounded,
      'title': 'SOC Analyst',
      'tag': 'BLUE TEAM',
      'month': 5,
      'day': 'A typical day',
      'work':
          'Review security alerts, check logs, validate suspicious activity, document evidence and escalate incidents to the right team.',
      'skills':
          'Networking, operating systems, log reading, attention to detail, clear writing and calm prioritization.',
      'path':
          'Start with computer basics, networking, security fundamentals, then SOC and incident-response missions.'
    },
    {
      'icon': Icons.bug_report_rounded,
      'title': 'Penetration Tester',
      'tag': 'AUTHORIZED TESTING',
      'month': 5,
      'day': 'A typical day',
      'work':
          'Agree written scope, assess approved lab systems, record reproducible evidence, explain impact and recommend fixes.',
      'skills':
          'Networking, Linux, web basics, security concepts, careful note-taking, ethics and report writing.',
      'path':
          'Build foundations first, learn web security, then practise only in explicitly assigned training labs.'
    },
    {
      'icon': Icons.manage_search_rounded,
      'title': 'Digital Forensics & Incident Response',
      'tag': 'DFIR',
      'month': 5,
      'day': 'A typical day',
      'work':
          'Help investigate security incidents, preserve evidence, build timelines, support containment and help teams recover.',
      'skills':
          'Operating systems, file systems, logs, evidence handling, documentation and analytical thinking.',
      'path':
          'Focus on OS basics, logs, security fundamentals, incident handling and portfolio case notes using fictional data.'
    },
    {
      'icon': Icons.fact_check_rounded,
      'title': 'Security Governance & Compliance',
      'tag': 'GRC',
      'month': 4,
      'day': 'A typical day',
      'work':
          'Help maintain policies, assess organizational risk, map controls to standards, prepare audit evidence and track remediation.',
      'skills':
          'Risk thinking, writing, communication, policy awareness, control design and attention to detail.',
      'path':
          'Study risk, the NIST Cybersecurity Framework, security policies, privacy and clear technical writing.'
    },
    {
      'icon': Icons.cloud_rounded,
      'title': 'Cloud Security',
      'tag': 'CLOUD',
      'month': 6,
      'day': 'A typical day',
      'work':
          'Review cloud identity and access, secure configurations and data handling, monitor activity and help teams follow shared responsibility.',
      'skills':
          'Networking, IAM, least privilege, cloud concepts, logging, configuration and automation basics.',
      'path':
          'Build networking and security fundamentals before exploring identity, shared responsibility and secure storage.'
    },
    {
      'icon': Icons.code_rounded,
      'title': 'Application Security',
      'tag': 'APPSEC',
      'month': 6,
      'day': 'A typical day',
      'work':
          'Work with developers to review application design, dependencies, authentication, access control, testing and secure fixes.',
      'skills':
          'Web fundamentals, programming, threat modeling, secure design, clear reports and teamwork.',
      'path':
          'Learn Python and the web, study OWASP concepts and use only the training labs provided by learning platforms.'
    },
  ];
  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
        SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            sliver: SliverList(
                delegate: SliverChildListDelegate([
              const PageHeading(
                  kicker: 'CAREER COMPASS',
                  title: 'Find your lane',
                  subtitle:
                      'You do not need to choose today. Learn the basics, then explore.'),
              const SizedBox(height: 13),
              NeonPanel(
                  padding: const EdgeInsets.all(15),
                  child: Row(children: [
                    const ByteMascot(size: 65, mood: 'thinking'),
                    const SizedBox(width: 12),
                    const Expanded(
                        child: Text(
                            'Cybersecurity is a team sport. These roles overlap, and people often move between them as they grow.',
                            style: TextStyle(
                                color: _white, fontSize: 12, height: 1.45)))
                  ])),
              const SizedBox(height: 14),
              for (final role in roles)
                _CareerCard(
                    role: role,
                    onExplore: () => onExplore(role['month'] as int)),
              const SizedBox(height: 6),
              const Text(
                  'Career titles and requirements vary by employer and country. The roadmap builds foundations; it does not promise a job or replace formal study.',
                  style: TextStyle(color: _muted, fontSize: 10, height: 1.45)),
            ])))
      ]);
}

class _CareerCard extends StatelessWidget {
  const _CareerCard({required this.role, required this.onExplore});
  final Map<String, Object> role;
  final VoidCallback onExplore;
  @override
  Widget build(BuildContext context) {
    final icon = role['icon'] as IconData;
    return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Container(
            decoration: BoxDecoration(
                color: _panel,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: _line)),
            child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                          color: _purple.withOpacity(.13),
                          borderRadius: BorderRadius.circular(13)),
                      child: Icon(icon, color: _purple)),
                  title: Text(role['title'] as String,
                      style: const TextStyle(
                          color: _white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14)),
                  subtitle: Text(role['tag'] as String,
                      style: const TextStyle(
                          color: _mint,
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1)),
                  iconColor: _muted,
                  collapsedIconColor: _muted,
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    _CareerText(
                        title: 'A typical day', body: role['work'] as String),
                    _CareerText(
                        title: 'Skills to build',
                        body: role['skills'] as String),
                    _CareerText(
                        title: 'Your learning path',
                        body: role['path'] as String),
                    SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                            onPressed: onExplore,
                            icon: const Icon(Icons.route_rounded, size: 16),
                            label: Text('EXPLORE MONTH ${role['month']}'))),
                  ],
                ))));
  }
}

class _CareerText extends StatelessWidget {
  const _CareerText({required this.title, required this.body});
  final String title, body;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(),
            style: const TextStyle(
                color: _cyan,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 1)),
        const SizedBox(height: 4),
        Text(body,
            style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.45))
      ]));
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen(
      {super.key,
      required this.data,
      required this.alarmStatus,
      required this.completedCount,
      required this.xp,
      required this.streak,
      required this.onMinutes,
      required this.onToggleDay,
      required this.onTime,
      required this.onSkill,
      required this.onReminders,
      required this.onEnablePermissions,
      required this.onTestAlarm,
      required this.onResetTimer});
  final Map<String, dynamic> data, alarmStatus;
  final int completedCount, xp, streak;
  final ValueChanged<int> onMinutes;
  final ValueChanged<int> onToggleDay;
  final ValueChanged<TimeOfDay> onTime;
  final ValueChanged<String> onSkill;
  final ValueChanged<bool> onReminders;
  final VoidCallback onEnablePermissions, onTestAlarm, onResetTimer;
  @override
  Widget build(BuildContext context) {
    final days = List<int>.from((data['days'] as List?) ?? const []);
    final time = TimeOfDay(
        hour: (data['hour'] as num?)?.toInt() ?? 18,
        minute: (data['minute'] as num?)?.toInt() ?? 30);
    final exact = alarmStatus['exact'] == true;
    final notifications = alarmStatus['notifications'] == true;
    final fullScreen = alarmStatus['fullScreen'] == true;
    return CustomScrollView(slivers: [
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          sliver: SliverList(
              delegate: SliverChildListDelegate([
            const PageHeading(
                kicker: 'YOUR CONTROL ROOM',
                title: 'Profile & schedule',
                subtitle:
                    'Change your routine whenever school or life gets busy.'),
            const SizedBox(height: 14),
            NeonPanel(
                padding: const EdgeInsets.all(15),
                child: Row(children: [
                  const ByteMascot(size: 68, mood: 'hello'),
                  const SizedBox(width: 13),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        const Text('YOUR PLAYER CARD',
                            style: TextStyle(
                                color: _mint,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.3)),
                        const SizedBox(height: 5),
                        Text('$xp XP',
                            style: const TextStyle(
                                fontSize: 24, fontWeight: FontWeight.w900)),
                        Text(
                            '$completedCount / 180 missions · $streak day streak',
                            style: const TextStyle(color: _muted, fontSize: 11))
                      ]))
                ])),
            const SizedBox(height: 17),
            const SectionEyebrow(number: '01', title: 'DAILY STUDY TIME'),
            const SizedBox(height: 9),
            Wrap(
                spacing: 7,
                runSpacing: 8,
                children: [15, 30, 45, 60, 90]
                    .map((v) => ChoiceChip(
                        label: Text('$v min'),
                        selected:
                            ((data['minutesPerDay'] as num?)?.toInt() ?? 45) ==
                                v,
                        onSelected: (_) => onMinutes(v)))
                    .toList()),
            const SizedBox(height: 18),
            const SectionEyebrow(number: '02', title: 'STUDY DAYS'),
            const SizedBox(height: 9),
            Wrap(
                spacing: 7,
                children: List.generate(7, (i) {
                  const labels = [
                    'Mon',
                    'Tue',
                    'Wed',
                    'Thu',
                    'Fri',
                    'Sat',
                    'Sun'
                  ];
                  return FilterChip(
                      label: Text(labels[i]),
                      selected: days.contains(i + 1),
                      onSelected: (_) => onToggleDay(i + 1));
                })),
            const SizedBox(height: 18),
            const SectionEyebrow(number: '03', title: 'REMINDER TIME'),
            const SizedBox(height: 8),
            NeonPanel(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  SwitchListTile(
                      title: const Text('Study reminder',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13)),
                      subtitle: const Text('Repeat on your selected days',
                          style: TextStyle(color: _muted, fontSize: 10)),
                      value: data['remindersEnabled'] == true,
                      activeColor: _mint,
                      onChanged: onReminders),
                  const Divider(color: _line, height: 1),
                  ListTile(
                      onTap: () async {
                        final picked = await showTimePicker(
                            context: context, initialTime: time);
                        if (picked != null) onTime(picked);
                      },
                      leading: const Icon(Icons.alarm_rounded, color: _cyan),
                      title: const Text('Daily reminder time',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800)),
                      subtitle: Text('Currently ${time.format(context)}',
                          style: const TextStyle(color: _muted, fontSize: 10)),
                      trailing: const Icon(Icons.edit_rounded,
                          color: _muted, size: 17))
                ])),
            const SizedBox(height: 17),
            const SectionEyebrow(number: '04', title: 'ALARM PERMISSIONS'),
            const SizedBox(height: 8),
            NeonPanel(
                padding: const EdgeInsets.all(13),
                child: Column(children: [
                  PermissionRow(label: 'Notifications', value: notifications),
                  const SizedBox(height: 8),
                  PermissionRow(label: 'Exact alarm access', value: exact),
                  const SizedBox(height: 8),
                  PermissionRow(
                      label: 'Full-screen alarm display', value: fullScreen),
                  const SizedBox(height: 10),
                  const Text(
                      'Android opens one permission step at a time. Return here and tap Review Permissions again for the next step. If exact alarms are denied, reminders may be delayed; full-screen display can also be restricted by some devices.',
                      style:
                          TextStyle(color: _muted, fontSize: 10, height: 1.4)),
                  const SizedBox(height: 10),
                  SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                          onPressed: onEnablePermissions,
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('REVIEW PERMISSIONS'))),
                  SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                          onPressed: onTestAlarm,
                          icon: const Icon(Icons.notifications_active_rounded),
                          label: const Text('TEST ALARM'),
                          style: FilledButton.styleFrom(
                              backgroundColor: _mint, foregroundColor: _ink)))
                ])),
            const SizedBox(height: 17),
            const SectionEyebrow(number: '05', title: 'STARTING LEVEL'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ChoiceChip(
                  label: const Text('Brand new'),
                  selected: data['skill'] == 'new',
                  onSelected: (_) => onSkill('new')),
              ChoiceChip(
                  label: const Text('Some basics'),
                  selected: data['skill'] == 'basics',
                  onSelected: (_) => onSkill('basics'))
            ]),
            const SizedBox(height: 17),
            const SectionEyebrow(number: 'LOCAL', title: 'DATA & PRIVACY'),
            const SizedBox(height: 8),
            NeonPanel(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.phone_android_rounded, color: _mint),
                        SizedBox(width: 8),
                        Text('Saved on this device',
                            style: TextStyle(fontWeight: FontWeight.w900))
                      ]),
                      const SizedBox(height: 7),
                      const Text(
                          'LockedIn has no account, no subscription, no ads and no paid AI dependency. Study history, settings and XP are saved in local app storage.',
                          style: TextStyle(
                              color: _muted, fontSize: 11, height: 1.45)),
                      const SizedBox(height: 8),
                      TextButton.icon(
                          onPressed: onResetTimer,
                          icon: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: const Text('RESET FOCUS TIMER'))
                    ])),
            const SizedBox(height: 12),
            const Text(
                'Reminder reliability depends on Android permissions, notification settings, battery management and Do Not Disturb. Use Test Alarm after setup.',
                style: TextStyle(color: _muted, fontSize: 10, height: 1.45)),
          ])))
    ]);
  }
}

class PermissionRow extends StatelessWidget {
  const PermissionRow({super.key, required this.label, required this.value});
  final String label;
  final bool value;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(value ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            color: value ? _mint : _orange, size: 17),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700))),
        Text(value ? 'ALLOWED' : 'NEEDS SETUP',
            style: TextStyle(
                color: value ? _mint : _orange,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: .7))
      ]);
}

class BuddyBubble extends StatelessWidget {
  const BuddyBubble({super.key, required this.message, required this.mood});
  final String message, mood;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
          color: _purple.withOpacity(.08),
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: _purple.withOpacity(.25))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ByteMascot(size: 52, mood: mood),
        const SizedBox(width: 11),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('BYTE · YOUR STUDY BUDDY',
              style: TextStyle(
                  color: _purple,
                  fontWeight: FontWeight.w900,
                  fontSize: 9,
                  letterSpacing: 1.1)),
          const SizedBox(height: 5),
          Text(message,
              style:
                  const TextStyle(color: _white, fontSize: 11.5, height: 1.45))
        ]))
      ]));
}

class NeonPanel extends StatelessWidget {
  const NeonPanel(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
      padding: padding,
      decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF142238), Color(0xFF101A2A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _line),
          boxShadow: const [
            BoxShadow(
                color: Color(0x18000000), blurRadius: 18, offset: Offset(0, 8))
          ]),
      child: child);
}

class PageHeading extends StatelessWidget {
  const PageHeading(
      {super.key,
      required this.kicker,
      required this.title,
      required this.subtitle});
  final String kicker, title, subtitle;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(kicker,
            style: const TextStyle(
                color: _mint,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.8)),
        const SizedBox(height: 4),
        Text(title,
            style: const TextStyle(
                color: _white,
                fontSize: 27,
                fontWeight: FontWeight.w900,
                letterSpacing: -.6)),
        const SizedBox(height: 5),
        Text(subtitle,
            style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.4))
      ]);
}

class SectionEyebrow extends StatelessWidget {
  const SectionEyebrow({super.key, required this.number, required this.title});
  final String number, title;
  @override
  Widget build(BuildContext context) => Row(children: [
        Text(number,
            style: const TextStyle(
                color: _mint, fontSize: 10, fontWeight: FontWeight.w900)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    color: _white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1)))
      ]);
}

class StatPill extends StatelessWidget {
  const StatPill(
      {super.key, required this.icon, required this.value, required this.tint});
  final IconData icon;
  final String value;
  final Color tint;
  @override
  Widget build(BuildContext context) => Expanded(
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _line)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: tint, size: 14),
            const SizedBox(width: 5),
            Flexible(
                child: Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: _white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900)))
          ])));
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(
      {required this.icon,
      required this.title,
      required this.color,
      required this.onTap});
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
      color: _panel,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 7),
                Text(title,
                    style: const TextStyle(
                        color: _white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800))
              ]))));
}

class _MiniFact extends StatelessWidget {
  const _MiniFact(
      {required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: _mint, size: 21),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  color: _white, fontWeight: FontWeight.w900, fontSize: 13)),
          Text(subtitle, style: const TextStyle(color: _muted, fontSize: 10))
        ]))
      ]);
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_mint, _cyan]),
          borderRadius: BorderRadius.circular(size * .29),
          boxShadow: [
            BoxShadow(
                color: _mint.withOpacity(.24), blurRadius: 14, spreadRadius: 1)
          ]),
      child: Icon(Icons.bolt_rounded, color: _ink, size: size * .67));
}

class ByteMascot extends StatelessWidget {
  const ByteMascot({super.key, this.size = 72, this.mood = 'hello'});
  final double size;
  final String mood;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .96, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) => Transform.scale(
              scale: scale, child: CustomPaint(painter: BytePainter(mood)))));
}

class BytePainter extends CustomPainter {
  BytePainter(this.mood);
  final String mood;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final p = Paint()..style = PaintingStyle.fill;
    final center = Offset(size.width / 2, size.height / 2);
    p.color = _purple.withOpacity(.14);
    canvas.drawCircle(center, size.width * .47, p);
    p.color = const Color(0xFF27334E);
    final head = RRect.fromRectAndRadius(
        Rect.fromLTWH(15 * s, 25 * s, 70 * s, 61 * s), Radius.circular(19 * s));
    canvas.drawRRect(head, p);
    p.color = _mint;
    p.style = PaintingStyle.stroke;
    p.strokeWidth = 3 * s;
    canvas.drawRRect(head, p);
    p.style = PaintingStyle.fill;
    final ear = Path()
      ..moveTo(23 * s, 32 * s)
      ..lineTo(18 * s, 9 * s)
      ..lineTo(42 * s, 24 * s)
      ..close();
    final ear2 = Path()
      ..moveTo(77 * s, 32 * s)
      ..lineTo(82 * s, 9 * s)
      ..lineTo(58 * s, 24 * s)
      ..close();
    p.color = _purple;
    canvas.drawPath(ear, p);
    canvas.drawPath(ear2, p);
    p.color = _cyan;
    canvas.drawCircle(Offset(36 * s, 53 * s), 5 * s, p);
    canvas.drawCircle(Offset(64 * s, 53 * s), 5 * s, p);
    p.color = _mint;
    canvas.drawCircle(Offset(36 * s, 53 * s), 2 * s, p);
    canvas.drawCircle(Offset(64 * s, 53 * s), 2 * s, p);
    p.color = _pink.withOpacity(.7);
    canvas.drawCircle(Offset(25 * s, 66 * s), 4 * s, p);
    canvas.drawCircle(Offset(75 * s, 66 * s), 4 * s, p);
    p.color = _white;
    p.style = PaintingStyle.stroke;
    p.strokeWidth = 2.4 * s;
    p.strokeCap = StrokeCap.round;
    final mouth = Path()..moveTo(42 * s, 68 * s);
    if (mood == 'sleep') {
      mouth.lineTo(58 * s, 68 * s);
    } else if (mood == 'thinking') {
      mouth.quadraticBezierTo(53 * s, 72 * s, 60 * s, 67 * s);
    } else {
      mouth.quadraticBezierTo(50 * s, 78 * s, 59 * s, 68 * s);
    }
    canvas.drawPath(mouth, p);
    p.style = PaintingStyle.fill;
    p.color = _lime;
    canvas.drawCircle(Offset(50 * s, 18 * s), 4 * s, p);
    p.color = _cyan.withOpacity(.75);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(44 * s, 86 * s, 12 * s, 5 * s),
            Radius.circular(2 * s)),
        p);
  }

  @override
  bool shouldRepaint(covariant BytePainter oldDelegate) =>
      oldDelegate.mood != mood;
}

class GridPainter extends CustomPainter {
  const GridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF17283A).withOpacity(.35)
      ..strokeWidth = .6;
    const gap = 28.0;
    for (double x = 0; x < size.width; x += gap)
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    for (double y = 0; y < size.height; y += gap)
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    final glow = Paint()
      ..shader = RadialGradient(colors: [
        _mint.withOpacity(.055),
        Colors.transparent
      ]).createShader(
          Rect.fromCircle(center: Offset(size.width * .9, 80), radius: 210));
    canvas.drawRect(Offset.zero & size, glow);
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) => false;
}

class CelebrationLayer extends StatefulWidget {
  const CelebrationLayer({super.key});
  @override
  State<CelebrationLayer> createState() => _CelebrationLayerState();
}

class _CelebrationLayerState extends State<CelebrationLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800))
    ..forward();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _controller,
      builder: (context, _) =>
          CustomPaint(painter: ConfettiPainter(_controller.value)));
}

class ConfettiPainter extends CustomPainter {
  ConfettiPainter(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final colors = [_mint, _cyan, _purple, _lime, _orange, _pink];
    final paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < 54; i++) {
      final x0 = ((i * 37) % 101) / 100 * size.width;
      final y0 = -20.0 - ((i * 23) % 100).toDouble();
      final y = y0 + progress * (size.height + 80);
      final x = x0 + math.sin(progress * 7 + i) * 22;
      paint.color = colors[i % colors.length]
          .withOpacity((1.0 - progress).clamp(0.0, 1.0).toDouble());
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * 5.0 + i.toDouble());
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(-3, -6, 6, 12), const Radius.circular(2)),
          paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
