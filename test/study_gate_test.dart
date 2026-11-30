import 'package:duanju_app/local_profiles.dart';
import 'package:duanju_app/local_store.dart';
import 'package:duanju_app/study/study_gate.dart';
import 'package:duanju_app/study/study_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Future<LocalStore> _open() => openStore(const {}, hashProfilePin);

Future<void> _protectAdmin(LocalStore store, String pin) => store.saveProfile(
  id: 'default',
  name: '管理员',
  sources: const [],
  download: true,
  pin: pin,
);

Future<void> _addViewer(LocalStore store, String pin) => store.saveProfile(
  name: '访客',
  sources: const ['hongguo'],
  download: false,
  pin: pin,
);

void main() {
  test('无密码时只接受 888 并出现课程', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    expect(await session.submit('999'), isFalse);
    expect(gate.joined, isFalse);
    expect(await session.submit('888'), isTrue);
    expect(gate.joined, isTrue);
  });

  test('单用户有密码时第一遍就输密码', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    expect(await session.submit('888'), isFalse);
    expect(await session.submit('12345678'), isTrue);
    expect(gate.joined, isTrue);
  });

  test('多用户先姓名后密码，姓名一步永远报错', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    await _addViewer(store, '87654321');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    expect(session.stage, GateStage.name);
    expect(await session.submit('访客'), isFalse);
    expect(session.stage, GateStage.pin);
    expect(await session.submit('87654321'), isTrue);
    expect(store.profile.name, '访客');
    expect(gate.joined, isTrue);
  });

  test('多用户密码错误退回姓名', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    await _addViewer(store, '87654321');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    await session.submit('访客');
    expect(await session.submit('bad'), isFalse);
    expect(session.stage, GateStage.name);
    expect(await session.submit('不在名单'), isFalse);
    expect(await session.submit('87654321'), isFalse);
    expect(gate.joined, isFalse);
  });

  test('未设密码的用户不能作为入口', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    await store.saveProfile(
      name: '游客',
      sources: const ['hongguo'],
      download: false,
      pin: '',
    );
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    await session.submit('游客');
    expect(await session.submit('anything'), isFalse);
    expect(store.profile.name, '管理员');
    expect(gate.joined, isFalse);
  });

  test('课程只保留窗口时长，离开时重新计时', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);
    expect(await session.submit('12345678'), isTrue);

    now = now.add(const Duration(minutes: 4));
    expect(gate.joined, isTrue);
    gate.markLeft();
    now = now.add(const Duration(minutes: 4));
    expect(gate.joined, isTrue);

    now = now.add(const Duration(minutes: 2));
    expect(gate.joined, isFalse);
  });

  test('重启进程后课程消失', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);
    expect(await session.submit('12345678'), isTrue);
    expect(gate.joined, isTrue);

    final restarted = StudyGate(clock: () => now, store: StudyStore());
    await restarted.load();
    expect(restarted.joined, isFalse);
  });

  test('立即锁定清掉课程和失败计数', () async {
    var now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);
    expect(await session.submit('12345678'), isTrue);

    await gate.forgetAuthentication();
    expect(gate.joined, isFalse);
    expect(gate.failures, 0);
  });

  test('连续三次错误后出现冷却并落盘', () async {
    final now = DateTime(2026, 12, 1, 10);
    final store = await _open();
    await _protectAdmin(store, '12345678');
    final gate = StudyGate(clock: () => now, store: StudyStore());
    await gate.load();
    final session = GateSession(gate: gate, storeOf: () => store);

    for (var i = 0; i < 3; i++) {
      expect(await session.submit('wrong$i'), isFalse);
    }
    expect(gate.failures, 3);
    expect(gate.penalty(), greaterThan(Duration.zero));

    final reloaded = StudyGate(clock: () => now, store: StudyStore());
    await reloaded.load();
    expect(reloaded.failures, 3);
  });
}
