/// Remote ad-link configuration.
///
/// The values come from the `public.ad_config` singleton in Supabase. Empty,
/// null or malformed values degrade to safe local defaults so a bad remote
/// edit can never crash the app or surface a raw error to the user.
class AdLinkConfig {
  const AdLinkConfig({
    this.primaryAdUrl,
    this.fallbackAdUrl1,
    this.fallbackAdUrl2,
    this.adsEnabled = true,
    this.cooldownSeconds = 60,
    this.minAdSeconds = 10,
  });

  static const String defaultPrimaryUrl =
      'https://asiafilm.org/4/a86f7407e7125172849af73e15f93509';

  static const AdLinkConfig defaults = AdLinkConfig(
    primaryAdUrl: defaultPrimaryUrl,
    adsEnabled: true,
    cooldownSeconds: 60,
    minAdSeconds: 10,
  );

  final String? primaryAdUrl;
  final String? fallbackAdUrl1;
  final String? fallbackAdUrl2;
  final bool adsEnabled;
  final int cooldownSeconds;
  final int minAdSeconds;

  factory AdLinkConfig.fromMap(Map<String, dynamic> map) {
    return AdLinkConfig(
      primaryAdUrl: _cleanUrl(map['primary_ad_url']),
      fallbackAdUrl1: _cleanUrl(map['fallback_ad_url_1']),
      fallbackAdUrl2: _cleanUrl(map['fallback_ad_url_2']),
      adsEnabled: map['ads_enabled'] is bool
          ? map['ads_enabled'] as bool
          : defaults.adsEnabled,
      cooldownSeconds: _positiveInt(
        map['cooldown_seconds'],
        defaults.cooldownSeconds,
      ),
      minAdSeconds:
          _positiveInt(map['min_ad_seconds'], defaults.minAdSeconds),
    );
  }

  AdLinkConfig copyWith({
    String? primaryAdUrl,
    String? fallbackAdUrl1,
    String? fallbackAdUrl2,
    bool? adsEnabled,
    int? cooldownSeconds,
    int? minAdSeconds,
  }) {
    return AdLinkConfig(
      primaryAdUrl: primaryAdUrl ?? this.primaryAdUrl,
      fallbackAdUrl1: fallbackAdUrl1 ?? this.fallbackAdUrl1,
      fallbackAdUrl2: fallbackAdUrl2 ?? this.fallbackAdUrl2,
      adsEnabled: adsEnabled ?? this.adsEnabled,
      cooldownSeconds: cooldownSeconds ?? this.cooldownSeconds,
      minAdSeconds: minAdSeconds ?? this.minAdSeconds,
    );
  }

  static String? _cleanUrl(Object? value) {
    if (value is! String) return null;
    final String trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static int _positiveInt(Object? value, int fallback) {
    final int? parsed = switch (value) {
      final int v => v,
      final num v => v.toInt(),
      final String v => int.tryParse(v),
      _ => null,
    };
    return parsed == null || parsed < 0 ? fallback : parsed;
  }
}
