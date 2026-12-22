class LiveOffer {
  final String provider;
  final String title;
  final String description;
  final String url;
  final String validUntil;

  const LiveOffer({
    required this.provider,
    required this.title,
    this.description = '',
    this.url = '',
    this.validUntil = '',
  });

  Map<String, dynamic> toJson() => {
    'provider': provider,
    'title': title,
    'description': description,
    'url': url,
    'validUntil': validUntil,
  };

  factory LiveOffer.fromJson(Map<String, dynamic> json) {
    return LiveOffer(
      provider: (json['provider'] as String?)?.trim() ?? '',
      title: (json['title'] as String?)?.trim() ?? '',
      description: (json['description'] as String?)?.trim() ?? '',
      url: (json['url'] as String?)?.trim() ?? '',
      validUntil: (json['validUntil'] as String?)?.trim() ?? '',
    );
  }
}
