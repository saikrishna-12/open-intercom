enum NoiseProfile {
  quiet,
  normal,
  noisy,
}

extension NoiseProfileX on NoiseProfile {
  String get label => switch (this) {
    NoiseProfile.quiet => 'Quiet room',
    NoiseProfile.normal => 'Normal',
    NoiseProfile.noisy => 'Noisy area',
  };

  String get description => switch (this) {
    NoiseProfile.quiet =>
        'Soft gain, light noise suppression — best indoors with little background noise.',
    NoiseProfile.normal =>
        'Balanced echo cancel + noise suppression for typical rooms.',
    NoiseProfile.noisy =>
        'Strong noise suppression and high-pass filter for wind, traffic, or crowds.',
  };

  String get wire => name;

  static NoiseProfile fromWire(String? value) {
    return NoiseProfile.values.firstWhere(
      (e) => e.name == value,
      orElse: () => NoiseProfile.normal,
    );
  }
}

class AudioProfile {
  const AudioProfile({
    this.noise = NoiseProfile.normal,
    this.echoCancellation = true,
    this.noiseSuppression = true,
    this.autoGainControl = true,
    this.highpassFilter = true,
    this.typingNoiseDetection = false,
    this.calibratedAt,
    this.noiseFloorDb,
    this.speechPeakDb,
  });

  final NoiseProfile noise;
  final bool echoCancellation;
  final bool noiseSuppression;
  final bool autoGainControl;
  final bool highpassFilter;
  final bool typingNoiseDetection;
  final DateTime? calibratedAt;
  final double? noiseFloorDb;
  final double? speechPeakDb;

  /// WebRTC getUserMedia / applyConstraints map tuned per profile.
  Map<String, dynamic> get mediaConstraints {
    final aggressive = noise == NoiseProfile.noisy;
    final light = noise == NoiseProfile.quiet;
    return {
      'echoCancellation': echoCancellation,
      'noiseSuppression': noiseSuppression || aggressive,
      'autoGainControl': autoGainControl,
      'channelCount': 1,
      // Android/Chromium WebRTC extras (ignored if unsupported).
      'googEchoCancellation': echoCancellation,
      'googAutoGainControl': autoGainControl,
      'googNoiseSuppression': noiseSuppression || aggressive,
      'googHighpassFilter': highpassFilter || aggressive,
      'googTypingNoiseDetection': typingNoiseDetection || aggressive,
      'googNoiseSuppression2': aggressive,
      'googEchoCancellation2': echoCancellation && !light,
      'googAutoGainControl2': autoGainControl && !light,
    };
  }

  AudioProfile copyWith({
    NoiseProfile? noise,
    bool? echoCancellation,
    bool? noiseSuppression,
    bool? autoGainControl,
    bool? highpassFilter,
    bool? typingNoiseDetection,
    DateTime? calibratedAt,
    double? noiseFloorDb,
    double? speechPeakDb,
  }) {
    return AudioProfile(
      noise: noise ?? this.noise,
      echoCancellation: echoCancellation ?? this.echoCancellation,
      noiseSuppression: noiseSuppression ?? this.noiseSuppression,
      autoGainControl: autoGainControl ?? this.autoGainControl,
      highpassFilter: highpassFilter ?? this.highpassFilter,
      typingNoiseDetection: typingNoiseDetection ?? this.typingNoiseDetection,
      calibratedAt: calibratedAt ?? this.calibratedAt,
      noiseFloorDb: noiseFloorDb ?? this.noiseFloorDb,
      speechPeakDb: speechPeakDb ?? this.speechPeakDb,
    );
  }

  Map<String, dynamic> toJson() => {
    'noise': noise.wire,
    'echoCancellation': echoCancellation,
    'noiseSuppression': noiseSuppression,
    'autoGainControl': autoGainControl,
    'highpassFilter': highpassFilter,
    'typingNoiseDetection': typingNoiseDetection,
    'calibratedAt': calibratedAt?.toIso8601String(),
    'noiseFloorDb': noiseFloorDb,
    'speechPeakDb': speechPeakDb,
  };

  factory AudioProfile.fromJson(Map<String, dynamic> json) {
    return AudioProfile(
      noise: NoiseProfileX.fromWire(json['noise'] as String?),
      echoCancellation: json['echoCancellation'] as bool? ?? true,
      noiseSuppression: json['noiseSuppression'] as bool? ?? true,
      autoGainControl: json['autoGainControl'] as bool? ?? true,
      highpassFilter: json['highpassFilter'] as bool? ?? true,
      typingNoiseDetection: json['typingNoiseDetection'] as bool? ?? false,
      calibratedAt: DateTime.tryParse(json['calibratedAt'] as String? ?? ''),
      noiseFloorDb: (json['noiseFloorDb'] as num?)?.toDouble(),
      speechPeakDb: (json['speechPeakDb'] as num?)?.toDouble(),
    );
  }

  /// Pick a profile from measured levels (speech_to_text sound meter).
  static AudioProfile fromCalibration({
    required double noiseFloor,
    required double speechPeak,
  }) {
    final margin = speechPeak - noiseFloor;
    final NoiseProfile noise;
    if (noiseFloor > 45 || margin < 8) {
      noise = NoiseProfile.noisy;
    } else if (noiseFloor < 20 && margin > 15) {
      noise = NoiseProfile.quiet;
    } else {
      noise = NoiseProfile.normal;
    }
    return AudioProfile(
      noise: noise,
      echoCancellation: true,
      noiseSuppression: true,
      autoGainControl: true,
      highpassFilter: noise != NoiseProfile.quiet,
      typingNoiseDetection: noise == NoiseProfile.noisy,
      calibratedAt: DateTime.now(),
      noiseFloorDb: noiseFloor,
      speechPeakDb: speechPeak,
    );
  }
}
