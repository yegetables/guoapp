import 'dart:math';

import '../local_store.dart';
import 'gate_log.dart';
import 'study_data.dart';
import 'study_store.dart';

enum GateStage { code, name, pin }

class StudyGate {
  StudyGate({DateTime Function()? clock, StudyStore? store})
    : _clock = clock ?? DateTime.now,
      _store = store ?? StudyStore();

  static final shared = StudyGate();

  static const graceChoices = [2, 5, 10, 30];
  static const defaultGraceMinutes = 5;

  final DateTime Function() _clock;
  final StudyStore _store;

  var _loaded = false;
  var _pass = false;
  DateTime? _shownAt;
  var _graceMinutes = defaultGraceMinutes;
  var _failures = 0;
  DateTime? _retryAfter;

  bool get joined => window != null;
  int get graceMinutes => _graceMinutes;
  int get failures => _failures;

  Duration? get window {
    if (!_pass) return null;
    final shown = _shownAt;
    if (shown == null) return null;
    final left = Duration(minutes: _graceMinutes) - _clock().difference(shown);
    return left <= Duration.zero ? null : left;
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final state = await _store.loadGate();
    _graceMinutes = state.graceMinutes;
    _failures = state.failures;
    _retryAfter = state.retryAfter;
  }

  void markJoined() {
    _pass = true;
    _shownAt = _clock();
  }

  void markLeft() {
    if (!_pass) return;
    _shownAt = _clock();
  }

  Future<void> setGraceMinutes(int minutes) async {
    final value = minutes.clamp(1, 120);
    if (value == _graceMinutes) return;
    _graceMinutes = value;
    await _save();
  }

  Future<void> forgetAuthentication() async {
    _pass = false;
    _shownAt = null;
    _failures = 0;
    _retryAfter = null;
    await _save();
  }

  Duration penalty() {
    final retry = _retryAfter;
    if (retry == null) return Duration.zero;
    final wait = retry.difference(_clock());
    return wait.isNegative ? Duration.zero : wait;
  }

  Future<void> recordFailure() async {
    _failures++;
    if (_failures >= 3) {
      _retryAfter = _clock().add(Duration(seconds: min(_failures * 2, 30)));
    }
    await _save();
  }

  Future<void> resetFailures() async {
    if (_failures == 0 && _retryAfter == null) return;
    _failures = 0;
    _retryAfter = null;
    await _save();
  }

  Future<void> _save() => _store.saveGate(
    StudyGateState(
      graceMinutes: _graceMinutes,
      failures: _failures,
      retryAfter: _retryAfter,
    ),
  );
}

class GateSession {
  GateSession({required this.gate, required this.storeOf});

  final StudyGate gate;
  final LocalStore? Function() storeOf;

  GateStage _stage = GateStage.code;
  var _started = false;
  String? _name;

  GateStage get stage => _started ? _stage : _initialStage(storeOf());

  Future<bool> submit(String input) async {
    await gate.load();
    final store = storeOf();
    if (!_started) {
      _started = true;
      _stage = _initialStage(store);
      GateLog.add(
        'gate start stage=${_stage.name} '
        'profiles=${store?.profiles.length ?? 0}',
      );
    }
    return switch (_stage) {
      GateStage.code => await _submitCode(input, store),
      GateStage.name => await _submitName(input),
      GateStage.pin => await _submitPin(input, store),
    };
  }

  GateStage _initialStage(LocalStore? store) {
    if (store == null || store.configurationError != null) {
      return GateStage.code;
    }
    if (store.profiles.length > 1) return GateStage.name;
    return store.profile.protected ? GateStage.pin : GateStage.code;
  }

  Future<bool> _submitCode(String input, LocalStore? store) async {
    if (input != '888') {
      GateLog.add('gate code fail len=${input.length}');
      return false;
    }
    if (store == null || store.configurationError != null) {
      GateLog.add('gate code ok fallback=1');
      return true;
    }
    gate.markJoined();
    GateLog.add('gate code ok joined=1');
    return true;
  }

  Future<bool> _submitName(String input) async {
    _name = input.trim();
    _stage = GateStage.pin;
    GateLog.add('gate name sent len=${input.length}');
    return false;
  }

  Future<bool> _submitPin(String input, LocalStore? store) async {
    if (store == null) {
      GateLog.add('gate pin fail reason=store fails=${gate.failures} back=pin');
      return false;
    }
    final multi = store.profiles.length > 1;
    final name = _name;
    final matches = name == null
        ? [store.profile]
        : store.profiles
              .where((profile) => profile.name.trim() == name)
              .toList();
    if (matches.isEmpty) {
      await gate.recordFailure();
      _name = null;
      _stage = multi ? GateStage.name : GateStage.pin;
      GateLog.add(
        'gate pin fail reason=name fails=${gate.failures} '
        'back=${_stage.name}',
      );
      return false;
    }
    final wait = gate.penalty();
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    final target = matches.first;
    if (!target.protected) {
      await gate.recordFailure();
      _name = null;
      _stage = multi ? GateStage.name : GateStage.pin;
      GateLog.add(
        'gate pin fail reason=open fails=${gate.failures} '
        'back=${_stage.name}',
      );
      return false;
    }
    try {
      await store.switchProfile(target.id, pin: input);
    } catch (_) {
      await gate.recordFailure();
      if (multi) {
        _name = null;
        _stage = GateStage.name;
      }
      GateLog.add(
        'gate pin fail reason=pin fails=${gate.failures} '
        'back=${_stage.name}',
      );
      return false;
    }
    await gate.resetFailures();
    gate.markJoined();
    GateLog.add('gate pin ok profile=${target.id}');
    return true;
  }
}
