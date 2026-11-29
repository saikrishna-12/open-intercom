import 'dart:convert';

/// Payload encoded in join QR codes / share text.
class JoinInvite {
  const JoinInvite({
    required this.hostIp,
    this.port = 7420,
    this.roomId,
  });

  final String hostIp;
  final int port;
  final String? roomId;

  static const appId = 'neartalk';
  static const version = 1;

  Map<String, dynamic> toJson() => {
    'v': version,
    'app': appId,
    'ip': hostIp,
    'port': port,
    if (roomId != null && roomId!.isNotEmpty) 'room': roomId,
  };

  String toQrPayload() => jsonEncode(toJson());

  String get shareText {
    final room = (roomId == null || roomId!.isEmpty) ? '' : ' room $roomId';
    return 'NearTalk$room → $hostIp:$port';
  }

  /// Parses QR / pasted invite text.
  static JoinInvite? tryParse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    // JSON payload from our QR generator.
    if (text.startsWith('{')) {
      try {
        final json = jsonDecode(text) as Map<String, dynamic>;
        final ip = json['ip'] as String?;
        if (ip == null || ip.isEmpty) return null;
        final port = (json['port'] as num?)?.toInt() ?? 7420;
        final room = json['room'] as String?;
        return JoinInvite(hostIp: ip, port: port, roomId: room);
      } catch (_) {
        return null;
      }
    }

    // neartalk://join?ip=...&port=...&room=...
    // Legacy scheme openintercom:// is still accepted for old QR codes.
    final uri = Uri.tryParse(text);
    if (uri != null) {
      final scheme = uri.scheme.toLowerCase();
      final isNearTalkScheme =
          scheme == 'neartalk' ||
          scheme == 'openintercom' ||
          uri.host == 'join' ||
          uri.path.contains('join');
      if (isNearTalkScheme) {
        final ip = uri.queryParameters['ip'];
        if (ip != null && ip.isNotEmpty) {
          final port =
              int.tryParse(uri.queryParameters['port'] ?? '') ?? 7420;
          return JoinInvite(
            hostIp: ip,
            port: port,
            roomId: uri.queryParameters['room'],
          );
        }
      }
    }

    // Plain "ip:port" or bare IP.
    final hostPort = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d{2,5}))?$');
    final match = hostPort.firstMatch(text);
    if (match != null) {
      return JoinInvite(
        hostIp: match.group(1)!,
        port: int.tryParse(match.group(2) ?? '') ?? 7420,
      );
    }

    // Share text containing an IP:port.
    final embedded = RegExp(
      r'(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})',
    ).firstMatch(text);
    if (embedded != null) {
      return JoinInvite(
        hostIp: embedded.group(1)!,
        port: int.parse(embedded.group(2)!),
      );
    }

    return null;
  }
}
