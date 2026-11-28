import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/participant.dart';
import '../models/room_message.dart';

typedef RoomSnapshotListener = void Function(RoomSnapshot snapshot);
typedef HostSignalHandler = void Function(String fromId, RoomMessage message);

class RoomSnapshot {
  const RoomSnapshot({
    required this.roomId,
    required this.hostIp,
    required this.port,
    required this.mode,
    required this.participants,
    required this.selfId,
    this.talkingIds = const {},
  });

  final String roomId;
  final String hostIp;
  final int port;
  final ComMode mode;
  final List<Participant> participants;
  final String selfId;
  final Set<String> talkingIds;

  RoomSnapshot copyWith({
    ComMode? mode,
    List<Participant>? participants,
    Set<String>? talkingIds,
  }) {
    return RoomSnapshot(
      roomId: roomId,
      hostIp: hostIp,
      port: port,
      mode: mode ?? this.mode,
      participants: participants ?? this.participants,
      selfId: selfId,
      talkingIds: talkingIds ?? this.talkingIds,
    );
  }
}

/// Host-side WebSocket signaling server + WebRTC signal fan-out.
class SignalingServer {
  SignalingServer({
    required this.hostName,
    required this.hostIp,
    this.port = 7420,
  });

  final String hostName;
  final String hostIp;
  final int port;

  final _uuid = const Uuid();
  HttpServer? _server;
  final Map<String, WebSocket> _sockets = {};
  final Map<String, Participant> _participants = {};
  final Set<String> _talkingIds = {};
  late final String roomId;
  late final String hostId;
  ComMode mode = ComMode.fullDuplex;
  final _listeners = <RoomSnapshotListener>{};
  HostSignalHandler? onClientSignal;

  RoomSnapshot get snapshot => RoomSnapshot(
    roomId: roomId,
    hostIp: hostIp,
    port: port,
    mode: mode,
    participants: _participants.values.toList(growable: false),
    selfId: hostId,
    talkingIds: Set.unmodifiable(_talkingIds),
  );

  void addListener(RoomSnapshotListener listener) => _listeners.add(listener);
  void removeListener(RoomSnapshotListener listener) =>
      _listeners.remove(listener);

  void _notify() {
    final snap = snapshot;
    for (final listener in List.of(_listeners)) {
      listener(snap);
    }
  }

  Future<void> start() async {
    roomId = _uuid.v4().substring(0, 8).toUpperCase();
    hostId = _uuid.v4();

    _participants[hostId] = Participant(
      id: hostId,
      name: hostName,
      isHost: true,
    );

    _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_handleRequest);
    _notify();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path != '/ws') {
      request.response
        ..statusCode = HttpStatus.notFound
        ..write('OpenIntercom signaling — use /ws')
        ..close();
      return;
    }

    final socket = await WebSocketTransformer.upgrade(request);
    String? clientId;

    socket.listen(
      (data) {
        try {
          final json = jsonDecode(data as String) as Map<String, dynamic>;
          final msg = RoomMessage.fromJson(json);
          clientId = _handleClientMessage(socket, msg, clientId);
        } catch (_) {
          _send(socket, RoomMessage.error('Invalid message'));
        }
      },
      onDone: () => _removeClient(clientId),
      onError: (_) => _removeClient(clientId),
      cancelOnError: true,
    );
  }

  bool _isWebrtc(String type) =>
      type == RoomMessageType.webrtcOffer ||
      type == RoomMessageType.webrtcAnswer ||
      type == RoomMessageType.webrtcIce;

  String? _handleClientMessage(
    WebSocket socket,
    RoomMessage msg,
    String? existingId,
  ) {
    if (_isWebrtc(msg.type) && existingId != null) {
      onClientSignal?.call(existingId, msg);
      return existingId;
    }

    switch (msg.type) {
      case RoomMessageType.join:
        final id = msg.data['id'] as String? ?? _uuid.v4();
        final name = (msg.data['name'] as String?)?.trim();
        final participant = Participant(
          id: id,
          name: (name == null || name.isEmpty) ? 'Guest' : name,
        );
        _sockets[id] = socket;
        _participants[id] = participant;
        _send(
          socket,
          RoomMessage.welcome(
            roomId: roomId,
            hostIp: hostIp,
            port: port,
            mode: mode,
            participants: _participants.values.toList(),
            selfId: id,
          ),
        );
        _broadcast(
          RoomMessage.participantJoined(participant),
          except: id,
        );
        _notify();
        return id;

      case RoomMessageType.mute:
        final id = msg.data['id'] as String? ?? existingId;
        final muted = msg.data['muted'] as bool? ?? false;
        if (id != null && _participants.containsKey(id)) {
          _participants[id] = _participants[id]!.copyWith(muted: muted);
          if (muted) _talkingIds.remove(id);
          _broadcast(RoomMessage.mute(id: id, muted: muted));
          _notify();
        }
        return existingId;

      case RoomMessageType.talking:
        final id = msg.data['id'] as String? ?? existingId;
        final talking = msg.data['talking'] as bool? ?? false;
        if (id != null) {
          if (talking) {
            _talkingIds.add(id);
          } else {
            _talkingIds.remove(id);
          }
          _broadcast(RoomMessage.talking(id: id, talking: talking));
          _notify();
        }
        return existingId;

      case RoomMessageType.mediaReady:
        final id = msg.data['id'] as String? ?? existingId;
        if (id != null) {
          // Guest mic/WebRTC stack is ready — host can start the peer connection.
          onClientSignal?.call(id, RoomMessage.mediaReady(id: id));
        }
        return existingId;

      case RoomMessageType.setMode:
        _send(socket, RoomMessage.error('Only the host can change mode'));
        return existingId;

      case RoomMessageType.leave:
        _removeClient(msg.data['id'] as String? ?? existingId);
        return null;

      case RoomMessageType.ping:
        _send(socket, const RoomMessage(RoomMessageType.pong));
        return existingId;

      default:
        _send(socket, RoomMessage.error('Unknown type: ${msg.type}'));
        return existingId;
    }
  }

  void setMuted(bool muted) {
    final host = _participants[hostId];
    if (host == null) return;
    _participants[hostId] = host.copyWith(muted: muted);
    if (muted) _talkingIds.remove(hostId);
    _broadcast(RoomMessage.mute(id: hostId, muted: muted));
    _notify();
  }

  void setTalking(bool talking) {
    if (talking) {
      _talkingIds.add(hostId);
    } else {
      _talkingIds.remove(hostId);
    }
    _broadcast(RoomMessage.talking(id: hostId, talking: talking));
    _notify();
  }

  void setMode(ComMode next) {
    mode = next;
    _broadcast(RoomMessage.modeChanged(mode));
    _notify();
  }

  void sendTo(String clientId, RoomMessage message) {
    final socket = _sockets[clientId];
    if (socket == null) return;
    _send(socket, message);
  }

  void _removeClient(String? id) {
    if (id == null) return;
    _sockets.remove(id)?.close();
    _talkingIds.remove(id);
    if (_participants.remove(id) != null) {
      _broadcast(RoomMessage.participantLeft(id));
      onClientSignal?.call(id, RoomMessage.participantLeft(id));
      _notify();
    }
  }

  void _send(WebSocket socket, RoomMessage message) {
    if (socket.closeCode != null) return;
    socket.add(jsonEncode(message.toJson()));
  }

  void _broadcast(RoomMessage message, {String? except}) {
    final encoded = jsonEncode(message.toJson());
    for (final entry in _sockets.entries) {
      if (entry.key == except) continue;
      if (entry.value.closeCode != null) continue;
      entry.value.add(encoded);
    }
  }

  Future<void> stop() async {
    for (final socket in _sockets.values) {
      await socket.close();
    }
    _sockets.clear();
    _participants.clear();
    _talkingIds.clear();
    await _server?.close(force: true);
    _server = null;
    _listeners.clear();
    onClientSignal = null;
  }
}
