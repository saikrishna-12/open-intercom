import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/participant.dart';
import '../models/room_message.dart';
import 'signaling_server.dart';

typedef ClientSnapshotListener = void Function(RoomSnapshot snapshot);
typedef ClientErrorListener = void Function(String message);
typedef ClientSignalHandler = void Function(RoomMessage message);

/// Join an existing host room over WebSocket.
class SignalingClient {
  SignalingClient({
    required this.displayName,
    required this.hostIp,
    this.port = 7420,
  });

  final String displayName;
  final String hostIp;
  final int port;

  final _uuid = const Uuid();
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Completer<void>? _welcomeCompleter;
  late final String selfId;
  String roomId = '';
  String hostParticipantId = '';
  ComMode mode = ComMode.fullDuplex;
  List<Participant> participants = const [];
  Set<String> talkingIds = {};
  final _listeners = <ClientSnapshotListener>{};
  final _errorListeners = <ClientErrorListener>{};
  ClientSignalHandler? onSignal;
  bool _connected = false;
  bool _cancelled = false;

  bool get isConnected => _connected;

  RoomSnapshot get snapshot => RoomSnapshot(
    roomId: roomId,
    hostIp: hostIp,
    port: port,
    mode: mode,
    participants: participants,
    selfId: selfId,
    talkingIds: talkingIds,
  );

  void addListener(ClientSnapshotListener listener) => _listeners.add(listener);
  void removeListener(ClientSnapshotListener listener) =>
      _listeners.remove(listener);
  void addErrorListener(ClientErrorListener listener) =>
      _errorListeners.add(listener);
  void removeErrorListener(ClientErrorListener listener) =>
      _errorListeners.remove(listener);

  void _notify() {
    final snap = snapshot;
    for (final listener in List.of(_listeners)) {
      listener(snap);
    }
  }

  void _notifyError(String message) {
    for (final listener in List.of(_errorListeners)) {
      listener(message);
    }
  }

  /// Connects and waits until the host sends a welcome (or times out).
  Future<void> connect({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    _cancelled = false;
    selfId = _uuid.v4();
    _welcomeCompleter = Completer<void>();
    final uri = Uri.parse('ws://$hostIp:$port/ws');
    _channel = WebSocketChannel.connect(uri);
    await _channel!.ready.timeout(timeout);
    if (_cancelled) {
      await disconnect();
      throw StateError('Join cancelled');
    }

    _sub = _channel!.stream.listen(
      (data) {
        try {
          final json = jsonDecode(data as String) as Map<String, dynamic>;
          _handle(RoomMessage.fromJson(json));
        } catch (_) {
          _notifyError('Bad message from host');
        }
      },
      onDone: () {
        _connected = false;
        if (_welcomeCompleter != null && !_welcomeCompleter!.isCompleted) {
          _welcomeCompleter!.completeError(StateError('Host closed connection'));
        }
        _notify();
        _notifyError('Disconnected from host');
      },
      onError: (Object e) {
        _connected = false;
        if (_welcomeCompleter != null && !_welcomeCompleter!.isCompleted) {
          _welcomeCompleter!.completeError(e);
        }
        _notify();
        _notifyError('Connection error: $e');
      },
      cancelOnError: true,
    );

    _send(RoomMessage.join(id: selfId, name: displayName));
    await _welcomeCompleter!.future.timeout(timeout);
    if (_cancelled) {
      await disconnect();
      throw StateError('Join cancelled');
    }
  }

  Future<void> cancelConnect() async {
    _cancelled = true;
    if (_welcomeCompleter != null && !_welcomeCompleter!.isCompleted) {
      _welcomeCompleter!.completeError(StateError('Join cancelled'));
    }
    await disconnect();
  }

  void _handle(RoomMessage msg) {
    if (msg.type == RoomMessageType.webrtcOffer ||
        msg.type == RoomMessageType.webrtcAnswer ||
        msg.type == RoomMessageType.webrtcIce) {
      onSignal?.call(msg);
      return;
    }

    switch (msg.type) {
      case RoomMessageType.welcome:
        _connected = true;
        roomId = msg.data['roomId'] as String? ?? '';
        mode = ComModeX.fromWire(msg.data['mode'] as String?);
        participants = _parseParticipants(msg.data['participants']);
        hostParticipantId =
            participants.where((p) => p.isHost).map((p) => p.id).firstOrNull ??
            '';
        if (_welcomeCompleter != null && !_welcomeCompleter!.isCompleted) {
          _welcomeCompleter!.complete();
        }
        _notify();
        break;

      case RoomMessageType.participantJoined:
        final raw = msg.data['participant'];
        if (raw is Map) {
          final p = Participant.fromJson(Map<String, dynamic>.from(raw));
          participants = [...participants.where((x) => x.id != p.id), p];
          _notify();
        }
        break;

      case RoomMessageType.participantLeft:
        final id = msg.data['id'] as String?;
        if (id != null) {
          participants = participants.where((p) => p.id != id).toList();
          talkingIds = {...talkingIds}..remove(id);
          _notify();
        }
        break;

      case RoomMessageType.participants:
        participants = _parseParticipants(msg.data['participants']);
        _notify();
        break;

      case RoomMessageType.mute:
        final id = msg.data['id'] as String?;
        final muted = msg.data['muted'] as bool? ?? false;
        if (id != null) {
          participants = [
            for (final p in participants)
              if (p.id == id) p.copyWith(muted: muted) else p,
          ];
          if (muted) {
            talkingIds = {...talkingIds}..remove(id);
          }
          _notify();
        }
        break;

      case RoomMessageType.talking:
        final id = msg.data['id'] as String?;
        final talking = msg.data['talking'] as bool? ?? false;
        if (id != null) {
          final next = {...talkingIds};
          if (talking) {
            next.add(id);
          } else {
            next.remove(id);
          }
          talkingIds = next;
          _notify();
        }
        break;

      case RoomMessageType.modeChanged:
        mode = ComModeX.fromWire(msg.data['mode'] as String?);
        _notify();
        break;

      case RoomMessageType.error:
        _notifyError(msg.data['message'] as String? ?? 'Host error');
        break;
    }
  }

  List<Participant> _parseParticipants(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Participant.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  void setMuted(bool muted) {
    participants = [
      for (final p in participants)
        if (p.id == selfId) p.copyWith(muted: muted) else p,
    ];
    _send(RoomMessage.mute(id: selfId, muted: muted));
    _notify();
  }

  void sendSignal(RoomMessage message) => _send(message);

  void _send(RoomMessage message) {
    _channel?.sink.add(jsonEncode(message.toJson()));
  }

  Future<void> disconnect() async {
    try {
      if (_connected) {
        _send(RoomMessage.leave(selfId));
      }
    } catch (_) {}
    await _sub?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _connected = false;
    _listeners.clear();
    _errorListeners.clear();
    onSignal = null;
  }
}
