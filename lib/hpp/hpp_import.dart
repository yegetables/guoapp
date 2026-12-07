import 'dart:convert';
import 'dart:io';

import '../app_language.dart';
import '../core_bridge.dart';

class HppPluginRef {
  const HppPluginRef({
    required this.id,
    required this.name,
    required this.version,
    required this.url,
    this.description = '',
  });

  final String id;
  final String name;
  final String version;
  final String url;
  final String description;

  bool get isPluginFile => url.toLowerCase().contains('.js');
}

class HppImporter {
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14) guoapp-hpp-import/1.0';

  static Future<String> Function(Uri uri)? textFetcher;

  static bool looksLikePlugin(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null) return false;
    return uri.path.toLowerCase().endsWith('.js');
  }

  static Future<List<HppPluginRef>> subscription(String address) async {
    final uri = _parse(address);
    final body = await _fetch(uri);
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw AppFailure(tr('这不是有效的插件订阅清单'));
    }
    return parseSubscription(decoded, uri);
  }

  static List<HppPluginRef> parseSubscription(Object? decoded, Uri base) {
    if (decoded is! Map) throw AppFailure(tr('这不是有效的插件订阅清单'));
    final plugins = decoded['plugins'];
    if (plugins is! List || plugins.isEmpty) {
      throw AppFailure(tr('订阅清单里没有插件'));
    }
    final refs = <HppPluginRef>[];
    for (final row in plugins) {
      if (row is! Map) continue;
      final url = '${row['url'] ?? ''}'.trim();
      if (url.isEmpty) continue;
      final resolved = base.resolve(url).toString();
      refs.add(
        HppPluginRef(
          id: '${row['id'] ?? row['name'] ?? ''}'.trim(),
          name: '${row['name'] ?? row['id'] ?? ''}'.trim(),
          version: '${row['version'] ?? ''}'.trim(),
          url: resolved,
          description: '${row['description'] ?? ''}'.trim(),
        ),
      );
    }
    if (refs.isEmpty) throw AppFailure(tr('订阅清单里没有可导入的插件'));
    return refs;
  }

  static Future<String> source(String address) => _fetch(_parse(address));

  static Uri _parse(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AppFailure(tr('请填写以 http:// 或 https:// 开头的地址'));
    }
    return uri;
  }

  static Future<String> _fetch(Uri uri) async {
    final fetcher = textFetcher;
    if (fetcher != null) {
      return fetcher(uri);
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = _userAgent;
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppFailure(tr('请求失败：HTTP {0}', ['${response.statusCode}']));
      }
      final bytes = await response
          .fold<List<int>>(<int>[], (all, chunk) => all..addAll(chunk))
          .timeout(const Duration(seconds: 30));
      if (bytes.length > 2 * 1024 * 1024) {
        throw AppFailure(tr('文件过大'));
      }
      return utf8.decode(bytes, allowMalformed: true);
    } on SocketException catch (check) {
      throw AppFailure(tr('网络连接失败：{0}', [check.message]));
    } on HandshakeException {
      throw AppFailure(tr('无法建立安全连接'));
    } on HttpException catch (check) {
      throw AppFailure(check.message);
    } finally {
      client.close(force: true);
    }
  }
}
