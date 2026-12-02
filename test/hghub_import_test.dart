import 'package:duanju_app/core_bridge.dart';
import 'package:duanju_app/hghub/hghub_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('订阅清单相对地址按清单 URL 解析', () {
    final refs = HgHubImporter.parseSubscription({
      'name': 'HGhub 插件集',
      'plugins': [
        {
          'id': '4kav',
          'name': '4k-av',
          'version': '1.0.1',
          'url': 'plugins/4kav.js',
        },
        {
          'id': 'apple',
          'name': '小苹果',
          'version': '1.0.1',
          'url': 'https://cdn.example.com/apple.js',
        },
      ],
    }, Uri.parse('https://example.com/repo/manifest.json'));
    expect(refs, hasLength(2));
    expect(refs.first.url, 'https://example.com/repo/plugins/4kav.js');
    expect(refs[1].url, 'https://cdn.example.com/apple.js');
    expect(refs.first.isPluginFile, isTrue);
  });

  test('缺少插件时给出错误', () {
    expect(
      () => HgHubImporter.parseSubscription({
        'plugins': [],
      }, Uri.parse('https://a')),
      throwsA(isA<AppFailure>()),
    );
    expect(
      () => HgHubImporter.parseSubscription('nope', Uri.parse('https://a')),
      throwsA(isA<AppFailure>()),
    );
  });

  test('识别单文件插件地址', () {
    expect(HgHubImporter.looksLikePlugin('https://x/y/plugin.js'), isTrue);
    expect(HgHubImporter.looksLikePlugin('https://x/y/manifest.json'), isFalse);
    expect(HgHubImporter.looksLikePlugin('not a url'), isFalse);
  });
}
