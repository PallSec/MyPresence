/// Model konfigurasi per-aplikasi dan payload presence.
///
/// Format JSON ini adalah kontrak dengan sisi native:
/// `android/app/src/main/kotlin/id/mypresence/app/PresenceModels.kt`.
/// Jangan mengubah kunci tanpa mengubah kedua sisi.

/// Tipe aktivitas Discord (nilai dari enum discordpp::ActivityTypes).
enum PresenceType {
  playing(0, 'Playing', 'Memainkan'),
  listening(2, 'Listening', 'Mendengarkan'),
  watching(3, 'Watching', 'Menonton'),
  competing(5, 'Competing', 'Bersaing');

  const PresenceType(this.sdkValue, this.label, this.verb);
  final int sdkValue;
  final String label;
  final String verb;

  static PresenceType fromSdkValue(int value) {
    for (final type in PresenceType.values) {
      if (type.sdkValue == value) return type;
    }
    return PresenceType.playing;
  }
}

class PresenceButton {
  const PresenceButton({required this.label, required this.url});

  final String label;
  final String url;

  Map<String, dynamic> toJson() => {'label': label, 'url': url};

  factory PresenceButton.fromJson(Map<String, dynamic> json) =>
      PresenceButton(
        label: (json['label'] as String?) ?? '',
        url: (json['url'] as String?) ?? '',
      );

  PresenceButton copyWith({String? label, String? url}) => PresenceButton(
        label: label ?? this.label,
        url: url ?? this.url,
      );

  bool get isValid => label.trim().isNotEmpty && isHttpUrl(url);

  static bool isHttpUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}

class AppConfig {
  const AppConfig({
    required this.packageName,
    this.enabled = false, // Default SEMUA aplikasi: off.
    this.mode = 'auto',
    this.activityType = 0,
    this.name = '',
    this.details = '',
    this.state = '',
    this.largeImage = '',
    this.largeText = '',
    this.smallImage = '',
    this.smallText = '',
    this.showTimer = true,
    this.buttons = const [],
  });

  final String packageName;
  final bool enabled;
  final String mode; // 'auto' | 'custom'
  final int activityType;
  final String name;
  final String details;
  final String state;
  final String largeImage;
  final String largeText;
  final String smallImage;
  final String smallText;
  final bool showTimer;
  final List<PresenceButton> buttons;

  bool get isCustom => mode == 'custom';

  PresenceType get type => PresenceType.fromSdkValue(activityType);

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'enabled': enabled,
        'mode': mode,
        'activityType': activityType,
        'name': name,
        'details': details,
        'state': state,
        'largeImage': largeImage,
        'largeText': largeText,
        'smallImage': smallImage,
        'smallText': smallText,
        'showTimer': showTimer,
        'buttons': buttons.take(2).map((b) => b.toJson()).toList(),
      };

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
        packageName: (json['packageName'] as String?) ?? '',
        enabled: (json['enabled'] as bool?) ?? false,
        mode: (json['mode'] as String?) ?? 'auto',
        activityType: (json['activityType'] as num?)?.toInt() ?? 0,
        name: (json['name'] as String?) ?? '',
        details: (json['details'] as String?) ?? '',
        state: (json['state'] as String?) ?? '',
        largeImage: (json['largeImage'] as String?) ?? '',
        largeText: (json['largeText'] as String?) ?? '',
        smallImage: (json['smallImage'] as String?) ?? '',
        smallText: (json['smallText'] as String?) ?? '',
        showTimer: (json['showTimer'] as bool?) ?? true,
        buttons: ((json['buttons'] as List<dynamic>?) ?? [])
            .take(2)
            .whereType<Map>()
            .map(
              (e) => PresenceButton.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList(),
      );

  AppConfig copyWith({
    bool? enabled,
    String? mode,
    int? activityType,
    String? name,
    String? details,
    String? state,
    String? largeImage,
    String? largeText,
    String? smallImage,
    String? smallText,
    bool? showTimer,
    List<PresenceButton>? buttons,
  }) =>
      AppConfig(
        packageName: packageName,
        enabled: enabled ?? this.enabled,
        mode: mode ?? this.mode,
        activityType: activityType ?? this.activityType,
        name: name ?? this.name,
        details: details ?? this.details,
        state: state ?? this.state,
        largeImage: largeImage ?? this.largeImage,
        largeText: largeText ?? this.largeText,
        smallImage: smallImage ?? this.smallImage,
        smallText: smallText ?? this.smallText,
        showTimer: showTimer ?? this.showTimer,
        buttons: buttons ?? this.buttons,
      );

  /// Daftar pesan validasi untuk mode custom (kosong = valid).
  List<String> validateCustom() {
    final errors = <String>[];
    if (name.trim().isEmpty) errors.add('Nama wajib diisi.');
    if (details.trim().isEmpty && state.trim().isEmpty) {
      errors.add('Isi judul (details) atau keterangan (state).');
    }
    for (final image in [largeImage, smallImage]) {
      final trimmed = image.trim();
      // URL http(s) harus valid; kunci aset dari Portal (tanpa skema)
      // dibolehkan apa adanya.
      if (trimmed.startsWith('http') && !PresenceButton.isHttpUrl(trimmed)) {
        errors.add('Link foto harus URL http(s) yang valid, atau kunci aset dari Portal.');
      }
    }
    if (buttons.length > 2) errors.add('Maksimal 2 tombol.');
    for (final button in buttons) {
      if (!button.isValid) errors.add('Tombol "${button.label}" butuh label dan URL http(s) yang valid.');
    }
    return errors;
  }
}

class GlobalSettings {
  const GlobalSettings({
    this.defaultLargeImage = '',
    this.defaultLargeText = '',
  });

  final String defaultLargeImage;
  final String defaultLargeText;

  Map<String, dynamic> toJson() => {
        'defaultLargeImage': defaultLargeImage,
        'defaultLargeText': defaultLargeText,
      };

  factory GlobalSettings.fromJson(Map<String, dynamic> json) => GlobalSettings(
        defaultLargeImage: (json['defaultLargeImage'] as String?) ?? '',
        defaultLargeText: (json['defaultLargeText'] as String?) ?? '',
      );

  GlobalSettings copyWith({String? defaultLargeImage, String? defaultLargeText}) =>
      GlobalSettings(
        defaultLargeImage: defaultLargeImage ?? this.defaultLargeImage,
        defaultLargeText: defaultLargeText ?? this.defaultLargeText,
      );
}

/// Payload siap kirim ke native (sudah diselesaikan dari konfigurasi).
class PresencePayload {
  const PresencePayload({
    required this.type,
    required this.name,
    this.details = '',
    this.state = '',
    this.largeImage = '',
    this.largeText = '',
    this.smallImage = '',
    this.smallText = '',
    this.startMillis = 0,
    this.buttons = const [],
  });

  final PresenceType type;
  final String name;
  final String details;
  final String state;
  final String largeImage;
  final String largeText;
  final String smallImage;
  final String smallText;
  final int startMillis;
  final List<PresenceButton> buttons;

  Map<String, dynamic> toMethodCallArgs() => {
        'type': type.sdkValue,
        'name': name,
        'details': details,
        'state': state,
        'largeImage': largeImage,
        'largeText': largeText,
        'smallImage': smallImage,
        'smallText': smallText,
        'startMillis': startMillis,
        'buttons': buttons.take(2).map((b) => b.toJson()).toList(),
      };
}

/// Aturan penyelesaian konfigurasi — cermin dari
/// `NativeConfig.resolvePresence` di Kotlin. Digunakan untuk preview
/// dan tombol uji di UI.
PresencePayload resolvePresence(
  AppConfig config,
  String appLabel,
  GlobalSettings global, {
  int? startMillis,
}) {
  if (config.isCustom) {
    return PresencePayload(
      type: config.type,
      name: config.name.trim(),
      details: config.details.trim(),
      state: config.state.trim(),
      largeImage: config.largeImage.trim(),
      largeText: config.largeText.trim(),
      smallImage: config.smallImage.trim(),
      smallText: config.smallText.trim(),
      startMillis: config.showTimer ? (startMillis ?? DateTime.now().millisecondsSinceEpoch) : 0,
      buttons: config.buttons.take(2).toList(),
    );
  }
  return PresencePayload(
    type: PresenceType.playing,
    name: appLabel,
    details: 'Membuka $appLabel',
    state: '',
    largeImage: global.defaultLargeImage.trim(),
    largeText: global.defaultLargeText.trim().ifEmpty(appLabel),
    smallImage: '',
    smallText: '',
    startMillis: startMillis ?? DateTime.now().millisecondsSinceEpoch,
  );
}

extension _StringIfEmpty on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : trim();
}
