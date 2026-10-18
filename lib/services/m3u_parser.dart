import '../models/tv_channel.dart';

class M3uParser {
  static final RegExp _attributePattern = RegExp(r'([\w-]+)="([^"]*)"');

  static List<TvChannel> parse(String contents) {
    final channels = <TvChannel>[];
    String? name, group, logo, id;

    for (final rawLine in contents.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.toUpperCase().startsWith('#EXTINF:')) {
        final comma = line.indexOf(',');
        final header = comma >= 0 ? line.substring(0, comma) : line;
        final title = comma >= 0 ? line.substring(comma + 1).trim() : '';
        final attrs = <String, String>{};
        for (final m in _attributePattern.allMatches(header)) {
          attrs[m.group(1)!.toLowerCase()] = m.group(2)!.trim();
        }
        name = (attrs['tvg-name'] ?? '').trim();
        if (name!.isEmpty) name = title;
        group = (attrs['group-title'] ?? 'Other').trim();
        if (group!.isEmpty) group = 'Other';
        logo = (attrs['tvg-logo'] ?? '').trim();
        id = (attrs['tvg-id'] ?? '').trim();
        continue;
      }
      if (line.startsWith('#')) continue;

      final uri = Uri.tryParse(line);
      final valid = uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty;
      if (!valid || name == null) {
        name = null;
        group = null;
        logo = null;
        id = null;
        continue;
      }
      channels.add(TvChannel(
        name: name!.isEmpty ? uri!.host : name!,
        url: uri!.toString(),
        group: group ?? 'Other',
        logoUrl: (logo?.isNotEmpty ?? false) ? logo : null,
        tvgId: (id?.isNotEmpty ?? false) ? id : null,
      ));
      name = null;
      group = null;
      logo = null;
      id = null;
    }
    return channels;
  }
}
