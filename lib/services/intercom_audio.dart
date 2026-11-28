import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/audio_profile.dart';
import '../models/participant.dart';
import '../models/room_message.dart';
import 'audio_settings_store.dart';

typedef SignalSender = Future<void> Function(String toId, RoomMessage message);
typedef TalkingListener = void Function(String peerId, bool talking);

/// Host-star WebRTC audio: each guest talks to the host; host relays tracks.
class IntercomAudioSession {
  IntercomAudioSession({
    required this.selfId,
    required this.isHost,
    required this.sendSignal,
    this.onTalking,
  });

  final String selfId;
  final bool isHost;
  final SignalSender sendSignal;
  final TalkingListener? onTalking;

  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, RTCVideoRenderer> _renderers = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Set<String> _localAttached = {};
  final Set<String> _relayedTrackKeys = {};
  final Map<String, bool> _makingOffer = {};

  MediaStream? _localStream;
  MediaStreamTrack? _localAudioTrack;
  AudioProfile _audioProfile = const AudioProfile();
  ComMode _mode = ComMode.fullDuplex;
  bool _muted = false;
  bool _pttHeld = false;
  bool _disposed = false;

  AudioProfile get audioProfile => _audioProfile;

  bool get isTransmitting {
    if (_muted) return false;
    if (_mode == ComMode.pushToTalk) return _pttHeld;
    return true;
  }

  Future<void> start({
    required ComMode mode,
    required bool muted,
    AudioProfile? profile,
  }) async {
    _mode = mode;
    _muted = muted;
    _audioProfile = profile ?? await AudioSettingsStore().load();
    await _configureAudio();
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': _audioProfile.mediaConstraints,
      'video': false,
    });
    _localAudioTrack = _localStream!.getAudioTracks().first;
    await _applyProfileToTrack();
    _applyTransmitState();
  }

  Future<void> applyAudioProfile(AudioProfile profile) async {
    _audioProfile = profile;
    await _applyProfileToTrack();
  }

  Future<void> _applyProfileToTrack() async {
    final track = _localAudioTrack;
    if (track == null) return;
    try {
      await track.applyConstraints(_audioProfile.mediaConstraints);
    } catch (_) {
      // Device may ignore unsupported constraint keys.
    }
  }

  Future<void> _configureAudio() async {
    try {
      await Helper.setAndroidAudioConfiguration(
        AndroidAudioConfiguration.communication,
      );
    } catch (_) {}
    try {
      await Helper.setSpeakerphoneOn(true);
    } catch (_) {}
  }

  void setMode(ComMode mode) {
    _mode = mode;
    if (_mode == ComMode.fullDuplex) {
      _pttHeld = false;
    }
    _applyTransmitState();
    unawaited(_emitTalking(isTransmitting));
  }

  void setMuted(bool muted) {
    _muted = muted;
    if (muted) _pttHeld = false;
    _applyTransmitState();
    unawaited(_emitTalking(isTransmitting));
  }

  void setPttHeld(bool held) {
    if (_mode != ComMode.pushToTalk) return;
    _pttHeld = held && !_muted;
    _applyTransmitState();
    unawaited(_emitTalking(isTransmitting));
  }

  void _applyTransmitState() {
    _localAudioTrack?.enabled = isTransmitting;
  }

  Future<void> _emitTalking(bool talking) async {
    onTalking?.call(selfId, talking);
    if (!isHost) {
      await sendSignal(
        'host',
        RoomMessage.talking(id: selfId, talking: talking),
      );
    }
  }

  /// Host: open a peer connection to a newly joined guest.
  Future<void> connectToPeer(String peerId) async {
    if (_disposed || !isHost || peerId == selfId) return;
    if (_peers.containsKey(peerId)) return;

    final pc = await _createPeer(peerId);
    await _attachLocalTracks(peerId, pc);

    for (final entry in _remoteStreams.entries) {
      if (entry.key == peerId) continue;
      for (final track in entry.value.getAudioTracks()) {
        await _relayTrack(toPeerId: peerId, fromPeerId: entry.key, track: track, stream: entry.value);
      }
    }

    await _makeOffer(peerId, pc);
  }

  /// Guest: prepare connection slot for host (offer arrives from host).
  Future<void> ensureHostPeer(String hostId) async {
    if (_disposed || isHost) return;
    if (_peers.containsKey(hostId)) return;
    await _createPeer(hostId);
  }

  Future<void> handleSignal(String fromId, RoomMessage message) async {
    if (_disposed) return;
    switch (message.type) {
      case RoomMessageType.webrtcOffer:
        await _onOffer(fromId, message);
        break;
      case RoomMessageType.webrtcAnswer:
        await _onAnswer(fromId, message);
        break;
      case RoomMessageType.webrtcIce:
        await _onIce(fromId, message);
        break;
    }
  }

  Future<RTCPeerConnection> _createPeer(String peerId) async {
    final pc = await createPeerConnection({
      'sdpSemantics': 'unified-plan',
      'iceServers': <Map<String, dynamic>>[],
    });

    _peers[peerId] = pc;
    _makingOffer[peerId] = false;

    pc.onIceCandidate = (RTCIceCandidate? candidate) {
      if (candidate == null || candidate.candidate == null) return;
      unawaited(
        sendSignal(
          peerId,
          RoomMessage.webrtcIce(
            fromId: selfId,
            toId: peerId,
            candidate: candidate.toMap(),
          ),
        ),
      );
    };

    pc.onTrack = (RTCTrackEvent event) async {
      if (event.track.kind != 'audio') return;

      MediaStream stream;
      if (event.streams.isNotEmpty) {
        stream = event.streams.first;
      } else {
        stream = await createLocalMediaStream('remote_$peerId');
        await stream.addTrack(event.track);
      }
      _remoteStreams[peerId] = stream;
      await _attachRenderer(peerId, stream);

      if (isHost) {
        for (final otherId in _peers.keys) {
          if (otherId == peerId) continue;
          await _relayTrack(
            toPeerId: otherId,
            fromPeerId: peerId,
            track: event.track,
            stream: stream,
          );
          final otherPc = _peers[otherId];
          if (otherPc != null) {
            await _makeOffer(otherId, otherPc);
          }
        }
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        unawaited(pc.restartIce());
      }
    };

    return pc;
  }

  Future<void> _relayTrack({
    required String toPeerId,
    required String fromPeerId,
    required MediaStreamTrack track,
    required MediaStream stream,
  }) async {
    final key = '$fromPeerId->$toPeerId:${track.id}';
    if (_relayedTrackKeys.contains(key)) return;
    final pc = _peers[toPeerId];
    if (pc == null) return;
    try {
      await pc.addTrack(track, stream);
      _relayedTrackKeys.add(key);
    } catch (_) {}
  }

  Future<void> _attachLocalTracks(String peerId, RTCPeerConnection pc) async {
    if (_localAttached.contains(peerId)) return;
    final stream = _localStream;
    final track = _localAudioTrack;
    if (stream == null || track == null) return;
    await pc.addTrack(track, stream);
    _localAttached.add(peerId);
  }

  Future<void> _attachRenderer(String peerId, MediaStream stream) async {
    var renderer = _renderers[peerId];
    if (renderer == null) {
      renderer = RTCVideoRenderer();
      await renderer.initialize();
      _renderers[peerId] = renderer;
    }
    renderer.srcObject = stream;
  }

  Future<void> _makeOffer(String peerId, RTCPeerConnection pc) async {
    if (_makingOffer[peerId] == true) return;
    _makingOffer[peerId] = true;
    try {
      final offer = await pc.createOffer({
        'offerToReceiveAudio': 1,
        'offerToReceiveVideo': 0,
      });
      await pc.setLocalDescription(offer);
      await sendSignal(
        peerId,
        RoomMessage.webrtcOffer(
          fromId: selfId,
          toId: peerId,
          sdp: offer.toMap(),
        ),
      );
    } finally {
      _makingOffer[peerId] = false;
    }
  }

  Future<void> _onOffer(String fromId, RoomMessage message) async {
    final sdpMap = Map<String, dynamic>.from(message.data['sdp'] as Map);
    var pc = _peers[fromId];
    pc ??= await _createPeer(fromId);
    await _attachLocalTracks(fromId, pc);

    await pc.setRemoteDescription(
      RTCSessionDescription(
        sdpMap['sdp'] as String?,
        sdpMap['type'] as String?,
      ),
    );
    await _drainIce(fromId, pc);

    final answer = await pc.createAnswer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': 0,
    });
    await pc.setLocalDescription(answer);
    await sendSignal(
      fromId,
      RoomMessage.webrtcAnswer(
        fromId: selfId,
        toId: fromId,
        sdp: answer.toMap(),
      ),
    );
  }

  Future<void> _onAnswer(String fromId, RoomMessage message) async {
    final pc = _peers[fromId];
    if (pc == null) return;
    final sdpMap = Map<String, dynamic>.from(message.data['sdp'] as Map);
    await pc.setRemoteDescription(
      RTCSessionDescription(
        sdpMap['sdp'] as String?,
        sdpMap['type'] as String?,
      ),
    );
    await _drainIce(fromId, pc);
  }

  Future<void> _onIce(String fromId, RoomMessage message) async {
    final raw = Map<String, dynamic>.from(message.data['candidate'] as Map);
    final candidate = RTCIceCandidate(
      raw['candidate'] as String?,
      raw['sdpMid'] as String?,
      raw['sdpMLineIndex'] as int?,
    );
    final pc = _peers[fromId];
    if (pc == null) {
      (_pendingIce[fromId] ??= []).add(candidate);
      return;
    }
    final remote = await pc.getRemoteDescription();
    if (remote == null) {
      (_pendingIce[fromId] ??= []).add(candidate);
      return;
    }
    try {
      await pc.addCandidate(candidate);
    } catch (_) {}
  }

  Future<void> _drainIce(String peerId, RTCPeerConnection pc) async {
    final pending = _pendingIce.remove(peerId);
    if (pending == null) return;
    for (final c in pending) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> removePeer(String peerId) async {
    final pc = _peers.remove(peerId);
    await pc?.close();
    _remoteStreams.remove(peerId);
    _pendingIce.remove(peerId);
    _makingOffer.remove(peerId);
    _localAttached.remove(peerId);
    _relayedTrackKeys.removeWhere((k) => k.contains(peerId));
    final renderer = _renderers.remove(peerId);
    await renderer?.dispose();
  }

  Future<void> dispose() async {
    _disposed = true;
    _localAudioTrack?.enabled = false;
    for (final id in _peers.keys.toList()) {
      await removePeer(id);
    }
    await _localStream?.dispose();
    _localStream = null;
    _localAudioTrack = null;
  }
}
