import 'app_language.dart';

class SourceModule {
  const SourceModule({
    required this.id,
    required this.name,
    this.version = '',
    this.description = '',
    this.hosts = const [],
    this.capabilities = const [],
    this.adult = false,
    this.installed = false,
    this.previous = '',
    this.token = '',
    this.error = '',
  });
  factory SourceModule.fromJson(Map<String, dynamic> json) => SourceModule(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    version: json['version'] as String? ?? '',
    description: json['description'] as String? ?? '',
    hosts: (json['hosts'] as List? ?? const []).whereType<String>().toList(),
    capabilities: (json['capabilities'] as List? ?? const [])
        .whereType<String>()
        .toList(),
    adult: json['adult'] == true,
    installed: json['installed'] == true,
    previous: json['previous'] as String? ?? '',
    token: json['token'] as String? ?? '',
    error: json['error'] as String? ?? '',
  );
  final String id;
  final String name;
  final String version;
  final String description;
  final List<String> hosts;
  final List<String> capabilities;
  final bool adult;
  final bool installed;
  final String previous;
  final String token;
  final String error;
}

class ModuleIndexEntry {
  const ModuleIndexEntry({
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.repo = '',
    this.adult = false,
    this.bundled = false,
  });
  factory ModuleIndexEntry.fromJson(Map<String, dynamic> json) =>
      ModuleIndexEntry(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        version: json['version'] as String? ?? '',
        description: json['description'] as String? ?? '',
        repo: json['repo'] as String? ?? '',
        adult: json['adult'] == true,
        bundled: json['bundled'] == true,
      );
  final String id;
  final String name;
  final String version;
  final String description;
  final String repo;
  final bool adult;
  final bool bundled;
}

class ModuleHostPolicy {
  const ModuleHostPolicy({
    this.allowDynamic = false,
    this.hosts = const [],
    this.site = '',
  });

  factory ModuleHostPolicy.fromJson(Map<String, dynamic> json) =>
      ModuleHostPolicy(
        allowDynamic: json['allowDynamic'] == true,
        hosts: (json['hosts'] as List? ?? const []).whereType<String>().toList(),
        site: json['site'] as String? ?? '',
      );

  final bool allowDynamic;
  final List<String> hosts;
  final String site;
}

class ModuleStore {
  const ModuleStore(this.entries, {this.warning = ''});
  final List<ModuleIndexEntry> entries;
  final String warning;
}

final _moduleVersionPattern = RegExp(
  r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$',
);

class _ModuleVersion {
  const _ModuleVersion(this.core, this.pre);

  final List<int> core;
  final List<String>? pre;

  static _ModuleVersion? parse(String version) {
    final match = _moduleVersionPattern.firstMatch(version.trim());
    if (match == null) return null;
    return _ModuleVersion([
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ], match.group(4)?.split('.'));
  }

  int compareTo(_ModuleVersion other) {
    for (var index = 0; index < 3; index++) {
      final difference = core[index].compareTo(other.core[index]);
      if (difference != 0) return difference;
    }
    final left = pre;
    final right = other.pre;
    if (left == null && right == null) return 0;
    if (left == null) return 1;
    if (right == null) return -1;
    final length = left.length < right.length ? left.length : right.length;
    for (var index = 0; index < length; index++) {
      final leftNumber = int.tryParse(left[index]);
      final rightNumber = int.tryParse(right[index]);
      final difference = switch ((leftNumber, rightNumber)) {
        (final a?, final b?) => a.compareTo(b),
        (null, _?) => -1,
        (_?, null) => 1,
        _ => left[index].compareTo(right[index]),
      };
      if (difference != 0) return difference;
    }
    return left.length.compareTo(right.length);
  }
}

bool isNewerModuleVersion(String latest, String installed) {
  final next = _ModuleVersion.parse(latest);
  if (next == null) return false;
  final current = _ModuleVersion.parse(installed);
  if (current == null) return latest.trim() != installed.trim();
  return next.compareTo(current) > 0;
}

Map<String, String> get moduleCapabilityNames => {
  'search': tr('搜索'),
  'account': tr('账号登录'),
  'suggestions': tr('搜索联想'),
  'recommendations': tr('推荐'),
  'danmaku': tr('弹幕'),
  'devices': tr('设备注册'),
  'rankings': tr('榜单'),
  'seasons': tr('分季'),
  'cover': tr('封面'),
  'metadata': tr('补充信息'),
  'catalogState': tr('目录状态'),
};

String? missingSourceHint(Map<String, int> counts, String unit) {
  final total = counts.values.fold(0, (sum, count) => sum + count);
  return total == 0
      ? null
      : tr('有 {0} {1}来自未安装的站源，在 我的 › 模块 安装后恢复显示', [total, unit]);
}
