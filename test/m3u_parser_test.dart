import 'package:flutter_test/flutter_test.dart';
import 'package:remort_tv/services/m3u_parser.dart';

void main() {
  test('parses metadata and HTTP stream URLs', () {
    const playlist = '''#EXTM3U
#EXTINF:-1 tvg-id="one.test" tvg-name="One TV" tvg-logo="https://example.com/logo.png" group-title="News",One TV
https://example.com/live.m3u8
#EXTINF:-1 group-title="Sports",Sports Two
https://example.com/sport/index.m3u8
''';
    final channels = M3uParser.parse(playlist);
    expect(channels, hasLength(2));
    expect(channels.first.name, 'One TV');
    expect(channels.first.group, 'News');
    expect(channels.first.logoUrl, 'https://example.com/logo.png');
    expect(channels.first.tvgId, 'one.test');
    expect(channels.last.name, 'Sports Two');
  });

  test('ignores invalid relative URLs', () {
    const playlist = '''#EXTM3U
#EXTINF:-1,Invalid
relative/path.m3u8
#EXTINF:-1,Valid
https://example.com/valid.m3u8
''';
    final channels = M3uParser.parse(playlist);
    expect(channels, hasLength(1));
    expect(channels.single.url, 'https://example.com/valid.m3u8');
  });

  test('empty playlist returns no channels', () {
    expect(M3uParser.parse('#EXTM3U\\n# comment\\n'), isEmpty);
  });
}
