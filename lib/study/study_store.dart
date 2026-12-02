import 'package:shared_preferences/shared_preferences.dart';

import 'study_data.dart';

class StudyStore {
  static const _recordKey = 'studyRecord.v1';
  static const _gateKey = 'studyGate.v1';

  Future<StudyRecord> load() async {
    final preferences = await SharedPreferences.getInstance();
    return StudyRecord.decode(preferences.getString(_recordKey));
  }

  Future<void> save(StudyRecord record) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_recordKey, record.encode());
  }

  Future<StudyGateState> loadGate() async {
    final preferences = await SharedPreferences.getInstance();
    return StudyGateState.decode(preferences.getString(_gateKey));
  }

  Future<void> saveGate(StudyGateState state) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_gateKey, state.encode());
  }
}
