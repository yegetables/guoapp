import 'package:duanju_app/mcp/mcp_tools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('去掉与站源一致的 id 前缀', () {
    expect(stripModuleSourcePrefix('beabox:orZkW3', 'beabox'), 'orZkW3');
    expect(
      stripModuleSourcePrefix('hpp-madou:https://madou.club/a.html', 'hpp-madou'),
      'https://madou.club/a.html',
    );
    expect(
      stripModuleSourcePrefix(
        'chaoliu:chinese_content/345762/JUR-745',
        'chaoliu',
      ),
      'chinese_content/345762/JUR-745',
    );
  });

  test('前缀不匹配或为空时保持原样', () {
    expect(stripModuleSourcePrefix('hongguo:123', 'beabox'), 'hongguo:123');
    expect(stripModuleSourcePrefix('', 'beabox'), '');
    expect(stripModuleSourcePrefix('beabox', 'beabox'), 'beabox');
  });
}
