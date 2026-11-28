import 'participant.dart';

abstract final class RoomMessageType {
  static const join = 'join';
  static const welcome = 'welcome';
  static const participantJoined = 'participant_joined';
  static const participantLeft = 'participant_left';
  static const participants = 'participants';
  static const mute = 'mute';
  static const setMode = 'set_mode';
  static const modeChanged = 'mode_changed';
  static const error = 'error';
  static const leave = 'leave';
  static const ping = 'ping';
  static const pong = 'pong';
  static const webrtcOffer = 'webrtc_offer';
  static const webrtcAnswer = 'webrtc_answer';
  static const webrtcIce = 'webrtc_ice';
  static const talking = 'talking';
  static const mediaReady = 'media_ready';
}

class RoomMessage {
  const RoomMessage(this.type, [this.data = const {}]);

  final String type;
  final Map<String, dynamic> data;

  Map<String, dynamic> toJson() => {'type': type, ...data};

  factory RoomMessage.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String? ?? '';
    final data = Map<String, dynamic>.from(json)..remove('type');
    return RoomMessage(type, data);
  }

  static RoomMessage join({
    required String id,
    required String name,
  }) => RoomMessage(RoomMessageType.join, {'id': id, 'name': name});

  static RoomMessage welcome({
    required String roomId,
    required String hostIp,
    required int port,
    required ComMode mode,
    required List<Participant> participants,
    required String selfId,
  }) => RoomMessage(RoomMessageType.welcome, {
    'roomId': roomId,
    'hostIp': hostIp,
    'port': port,
    'mode': mode.wire,
    'selfId': selfId,
    'participants': participants.map((p) => p.toJson()).toList(),
  });

  static RoomMessage participantJoined(Participant participant) =>
      RoomMessage(RoomMessageType.participantJoined, {
        'participant': participant.toJson(),
      });

  static RoomMessage participantLeft(String id) =>
      RoomMessage(RoomMessageType.participantLeft, {'id': id});

  static RoomMessage participants(List<Participant> list) =>
      RoomMessage(RoomMessageType.participants, {
        'participants': list.map((p) => p.toJson()).toList(),
      });

  static RoomMessage mute({
    required String id,
    required bool muted,
  }) => RoomMessage(RoomMessageType.mute, {'id': id, 'muted': muted});

  static RoomMessage setMode(ComMode mode) =>
      RoomMessage(RoomMessageType.setMode, {'mode': mode.wire});

  static RoomMessage modeChanged(ComMode mode) =>
      RoomMessage(RoomMessageType.modeChanged, {'mode': mode.wire});

  static RoomMessage error(String message) =>
      RoomMessage(RoomMessageType.error, {'message': message});

  static RoomMessage leave(String id) =>
      RoomMessage(RoomMessageType.leave, {'id': id});

  static RoomMessage talking({
    required String id,
    required bool talking,
  }) => RoomMessage(RoomMessageType.talking, {'id': id, 'talking': talking});

  static RoomMessage mediaReady({required String id}) =>
      RoomMessage(RoomMessageType.mediaReady, {'id': id});

  static RoomMessage webrtcOffer({
    required String fromId,
    required String toId,
    required Map<String, dynamic> sdp,
  }) => RoomMessage(RoomMessageType.webrtcOffer, {
    'fromId': fromId,
    'toId': toId,
    'sdp': sdp,
  });

  static RoomMessage webrtcAnswer({
    required String fromId,
    required String toId,
    required Map<String, dynamic> sdp,
  }) => RoomMessage(RoomMessageType.webrtcAnswer, {
    'fromId': fromId,
    'toId': toId,
    'sdp': sdp,
  });

  static RoomMessage webrtcIce({
    required String fromId,
    required String toId,
    required Map<String, dynamic> candidate,
  }) => RoomMessage(RoomMessageType.webrtcIce, {
    'fromId': fromId,
    'toId': toId,
    'candidate': candidate,
  });
}
