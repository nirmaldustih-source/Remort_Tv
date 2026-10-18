class TvChannel {
  const TvChannel({
    required this.name,
    required this.url,
    this.group = 'Other',
    this.logoUrl,
    this.tvgId,
  });

  final String name;
  final String url;
  final String group;
  final String? logoUrl;
  final String? tvgId;

  String get id => url;
}
