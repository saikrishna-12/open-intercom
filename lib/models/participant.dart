enum ComMode { fullDuplex, pushToTalk }

extension ComModeX on ComMode {
  String get label => switch (this) {
    ComMode.fullDuplex => 'Full duplex',
    ComMode.pushToTalk => 'Push to talk',
  };

  String get wire => switch (this) {
    ComMode.fullDuplex => 'full_duplex',
    ComMode.pushToTalk => 'push_to_talk',
  };

  static ComMode fromWire(String? value) {
    return value == ComMode.pushToTalk.wire
        ? ComMode.pushToTalk
        : ComMode.fullDuplex;
  }
}

class Participant {
  const Participant({
    required this.id,
    required this.name,
    this.isHost = false,
    this.muted = false,
  });

  final String id;
  final String name;
  final bool isHost;
  final bool muted;

  Participant copyWith({
    String? id,
    String? name,
    bool? isHost,
    bool? muted,
  }) {
    return Participant(
      id: id ?? this.id,
      name: name ?? this.name,
      isHost: isHost ?? this.isHost,
      muted: muted ?? this.muted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'isHost': isHost,
    'muted': muted,
  };

  factory Participant.fromJson(Map<String, dynamic> json) {
    return Participant(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Guest',
      isHost: json['isHost'] as bool? ?? false,
      muted: json['muted'] as bool? ?? false,
    );
  }
}
