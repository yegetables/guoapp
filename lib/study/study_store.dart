import 'package:shared_preferences/shared_preferences.dart';

import 'study_data.dart';

class StudyStore {
  static const _recordKey = 'studyRecord.v1';

  Future<StudyRecord> load() async {
    final preferences = await SharedPreferences.getInstance();
    return StudyRecord.decode(preferences.getString(_recordKey));
  }

  Future<void> save(StudyRecord record) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_recordKey, record.encode());
  }
}
