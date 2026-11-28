import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/audio_profile.dart';
import '../models/join_invite.dart';
import '../models/participant.dart';
import '../models/room_message.dart';
import '../services/audio_settings_store.dart';
import '../services/intercom_audio.dart';
import '../services/signaling_client.dart';
import '../services/signaling_server.dart';
import '../services/voice_commands.dart';
import 'help_screen.dart';
import 'mic_calibration_screen.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen._({this.server, this.client})
    : assert(server != null || client != null);

  factory RoomScreen.host({required SignalingServer server}) =>
      RoomScreen._(server: server);

  factory RoomScreen.guest({required SignalingClient client}) =>
      RoomScreen._(client: client);

  final SignalingServer? server;
  final SignalingClient? client;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  RoomSnapshot? _snapshot;
  IntercomAudioSession? _audio;
  bool _leaving = false;
  bool _audioReady = false;
  String? _audioError;
  final Set<String> _talkingIds = {};
  final List<String> _pendingMediaReady = [];
  VoiceCommandService? _voice;
  bool _voiceListening = false;
  String? _voiceStatus;

  bool get _isHost => widget.server != null;

  @override
  void initState() {
    super.initState();
    if (widget.server != null) {
      _snapshot = widget.server!.snapshot;
      widget.server!.addListener(_onSnapshot);
      widget.server!.onClientSignal = _onHostSignal;
    } else {
      _snapshot = widget.client!.snapshot;
      widget.client!.addListener(_onSnapshot);
      widget.client!.addErrorListener(_onError);
      widget.client!.onSignal = _onGuestSignal;
    }
    unawaited(_startAudio());
  }

  Future<void> _startAudio() async {
    final snap = _snapshot;
    if (snap == null) return;

    final selfMuted = snap.participants
            .where((p) => p.id == snap.selfId)
            .map((p) => p.muted)
            .firstOrNull ??
        false;

    final audio = IntercomAudioSession(
      selfId: snap.selfId,
      isHost: _isHost,
      sendSignal: _sendSignal,
      onTalking: (id, talking) {
        if (_isHost) {
          widget.server?.setTalking(talking);
        }
        if (!mounted) return;
        setState(() {
          if (talking) {
            _talkingIds.add(id);
          } else {
            _talkingIds.remove(id);
          }
        });
      },
    );

    try {
      await audio.start(mode: snap.mode, muted: selfMuted);
      _audio = audio;

      if (_isHost) {
        for (final peerId in List<String>.from(_pendingMediaReady)) {
          await audio.connectToPeer(peerId);
        }
        _pendingMediaReady.clear();
      } else {
        final hostId = widget.client!.hostParticipantId;
        if (hostId.isNotEmpty) {
          await audio.ensureHostPeer(hostId);
        }
        widget.client?.sendSignal(RoomMessage.mediaReady(id: snap.selfId));
      }

      if (snap.mode == ComMode.fullDuplex && !selfMuted) {
        audio.setMode(snap.mode);
      }

      if (!mounted) return;
      setState(() {
        _audioReady = true;
        _audioError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _audioError = 'Audio failed to start: $e';
      });
    }
  }

  Future<void> _sendSignal(String toId, RoomMessage message) async {
    if (_isHost) {
      widget.server?.sendTo(toId, message);
    } else {
      widget.client?.sendSignal(message);
    }
  }

  void _onHostSignal(String fromId, RoomMessage message) {
    if (message.type == RoomMessageType.mediaReady) {
      if (_audio == null) {
        _pendingMediaReady.add(fromId);
      } else {
        unawaited(_audio!.connectToPeer(fromId));
      }
      return;
    }
    if (message.type == RoomMessageType.participantLeft) {
      unawaited(_audio?.removePeer(fromId));
      return;
    }
    unawaited(_audio?.handleSignal(fromId, message));
  }

  void _onGuestSignal(RoomMessage message) {
    final fromId = message.data['fromId'] as String? ??
        widget.client?.hostParticipantId ??
        '';
    if (fromId.isEmpty) return;
    unawaited(_audio?.handleSignal(fromId, message));
  }

  void _onSnapshot(RoomSnapshot snapshot) {
    if (!mounted) return;
    final prevMode = _snapshot?.mode;
    setState(() {
      _snapshot = snapshot;
      _talkingIds
        ..clear()
        ..addAll(snapshot.talkingIds);
    });
    if (prevMode != null && prevMode != snapshot.mode) {
      _audio?.setMode(snapshot.mode);
    }
  }

  void _onError(String message) {
    if (!mounted || _leaving) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    await _voice?.dispose();
    _voice = null;
    await _audio?.dispose();
    _audio = null;
    if (widget.server != null) {
      widget.server!.removeListener(_onSnapshot);
      widget.server!.onClientSignal = null;
      await widget.server!.stop();
    } else {
      widget.client!.removeListener(_onSnapshot);
      widget.client!.removeErrorListener(_onError);
      widget.client!.onSignal = null;
      await widget.client!.disconnect();
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _toggleMute() {
    final snap = _snapshot;
    if (snap == null) return;
    final self = snap.participants.where((p) => p.id == snap.selfId);
    final muted = self.isEmpty ? false : self.first.muted;
    _setMuted(!muted);
  }

  void _setMode(ComMode mode) {
    if (!_isHost) return;
    widget.server!.setMode(mode);
    _audio?.setMode(mode);
  }

  void _pttDown() => _audio?.setPttHeld(true);
  void _pttUp() => _audio?.setPttHeld(false);

  Future<void> _listenVoiceCommand() async {
    _voice ??= VoiceCommandService(
      onCommand: _onVoiceCommand,
      onStatus: (status) {
        if (!mounted) return;
        setState(() {
          _voiceStatus = status;
          _voiceListening = status.toLowerCase().contains('listening') ||
              (_voice?.isListening ?? false);
        });
      },
    );
    setState(() {
      _voiceListening = true;
      _voiceStatus = 'Listening…';
    });
    await _voice!.listenForCommand();
    if (mounted) {
      setState(() => _voiceListening = _voice?.isListening ?? false);
    }
  }

  void _onVoiceCommand(VoiceCommand command) {
    if (!mounted) return;
    switch (command) {
      case VoiceCommand.mute:
        _setMuted(true);
        _toast('Muted');
        break;
      case VoiceCommand.unmute:
        _setMuted(false);
        _toast('Unmuted');
        break;
      case VoiceCommand.fullDuplex:
        if (_isHost) {
          _setMode(ComMode.fullDuplex);
          _toast('Full duplex');
        } else {
          _toast('Only the host can change mode');
        }
        break;
      case VoiceCommand.pushToTalk:
        if (_isHost) {
          _setMode(ComMode.pushToTalk);
          _toast('Push to talk');
        } else {
          _toast('Only the host can change mode');
        }
        break;
      case VoiceCommand.leaveRoom:
        if (!_isHost) {
          unawaited(_leave());
        } else {
          _toast('Host: say “End room” to close for everyone');
        }
        break;
      case VoiceCommand.endRoom:
        if (_isHost) {
          unawaited(_leave());
        } else {
          _toast('Guests: say “Leave room”');
        }
        break;
      case VoiceCommand.help:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const HelpScreen()),
        );
        break;
    }
  }

  void _setMuted(bool muted) {
    final snap = _snapshot;
    if (snap == null) return;
    final self = snap.participants.where((p) => p.id == snap.selfId);
    final currently = self.isEmpty ? false : self.first.muted;
    if (currently == muted) {
      _audio?.setMuted(muted);
      return;
    }
    if (widget.server != null) {
      widget.server!.setMuted(muted);
    } else {
      widget.client!.setMuted(muted);
    }
    _audio?.setMuted(muted);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  JoinInvite? get _invite {
    final snap = _snapshot;
    if (snap == null) return null;
    return JoinInvite(
      hostIp: snap.hostIp,
      port: snap.port,
      roomId: snap.roomId,
    );
  }

  Future<void> _copyInvite() async {
    final invite = _invite;
    if (invite == null) return;
    await Clipboard.setData(ClipboardData(text: invite.shareText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Invite copied')),
    );
  }

  @override
  void dispose() {
    if (!_leaving) {
      _voice?.dispose();
      _audio?.dispose();
      widget.server?.removeListener(_onSnapshot);
      widget.server?.onClientSignal = null;
      widget.client?.removeListener(_onSnapshot);
      widget.client?.removeErrorListener(_onError);
      widget.client?.onSignal = null;
      widget.server?.stop();
      widget.client?.disconnect();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    final theme = Theme.of(context);
    final selfMuted = snap?.participants
            .where((p) => p.id == snap.selfId)
            .map((p) => p.muted)
            .firstOrNull ??
        false;
    final connected = _isHost || (widget.client?.isConnected ?? false);
    final invite = _invite;
    final isPtt = snap?.mode == ComMode.pushToTalk;
    final transmitting = _audio?.isTransmitting ?? false;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isHost ? 'Hosting room' : 'In room'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _leave,
          ),
          actions: [
            IconButton(
              tooltip: 'Help',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HelpScreen()),
                );
              },
              icon: const Icon(Icons.help_outline),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Chip(
                avatar: Icon(
                  connected ? Icons.circle : Icons.circle_outlined,
                  size: 12,
                  color: connected ? Colors.green : theme.colorScheme.error,
                ),
                label: Text(
                  !_audioReady
                      ? 'Audio…'
                      : connected
                          ? 'Live'
                          : 'Disconnected',
                ),
              ),
            ),
          ],
        ),
        body: snap == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_audioError != null)
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_audioError!),
                      ),
                    ),
                  if (_isHost && invite != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Text(
                              'Scan to join',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            QrImageView(
                              data: invite.toQrPayload(),
                              version: QrVersions.auto,
                              size: 200,
                              backgroundColor: Colors.white,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Guests must be on the same Wi-Fi/hotspot.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _InfoCard(
                    roomId: snap.roomId,
                    hostIp: snap.hostIp,
                    port: snap.port,
                    isHost: _isHost,
                    onCopyInvite: _copyInvite,
                  ),
                  const SizedBox(height: 20),
                  Text('Communication mode', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<ComMode>(
                    segments: const [
                      ButtonSegment(
                        value: ComMode.fullDuplex,
                        label: Text('Full duplex'),
                        icon: Icon(Icons.call),
                      ),
                      ButtonSegment(
                        value: ComMode.pushToTalk,
                        label: Text('PTT'),
                        icon: Icon(Icons.touch_app),
                      ),
                    ],
                    selected: {snap.mode},
                    onSelectionChanged: _isHost
                        ? (s) => _setMode(s.first)
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isPtt
                        ? 'Hold Push to talk to transmit. Release to listen only.'
                        : 'Full duplex: mic stays open unless you mute.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (isPtt) ...[
                    Listener(
                      onPointerDown: (_) => _pttDown(),
                      onPointerUp: (_) => _pttUp(),
                      onPointerCancel: (_) => _pttUp(),
                      child: SizedBox(
                        height: 88,
                        child: Material(
                          color: transmitting
                              ? theme.colorScheme.primary
                              : theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(16),
                          child: Center(
                            child: Text(
                              transmitting ? 'Talking…' : 'Hold to talk',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: transmitting
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.onSecondaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.tonalIcon(
                    onPressed: _toggleMute,
                    icon: Icon(selfMuted ? Icons.mic_off : Icons.mic),
                    label: Text(selfMuted ? 'Unmute myself' : 'Mute myself'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _voiceListening ? null : _listenVoiceCommand,
                    icon: Icon(
                      _voiceListening ? Icons.hearing : Icons.record_voice_over,
                    ),
                    label: Text(
                      _voiceListening ? 'Listening…' : 'Voice command',
                    ),
                  ),
                  if (_voiceStatus != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _voiceStatus!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const MicCalibrationScreen(),
                        ),
                      );
                      final profile = await AudioSettingsStore().load();
                      await _audio?.applyAudioProfile(profile);
                      if (mounted) {
                        _toast('Audio profile: ${profile.noise.label}');
                      }
                    },
                    icon: const Icon(Icons.graphic_eq),
                    label: const Text('Mic calibration'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _leave,
                    icon: const Icon(Icons.logout),
                    label: Text(_isHost ? 'End room' : 'Leave room'),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Participants (${snap.participants.length})',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...snap.participants.map((p) {
                    final talking = _talkingIds.contains(p.id);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: talking
                            ? theme.colorScheme.primary
                            : null,
                        foregroundColor: talking
                            ? theme.colorScheme.onPrimary
                            : null,
                        child: Text(
                          p.name.isEmpty ? '?' : p.name[0].toUpperCase(),
                        ),
                      ),
                      title: Text(
                        p.id == snap.selfId ? '${p.name} (you)' : p.name,
                      ),
                      subtitle: Text(
                        [
                          if (p.isHost) 'Host',
                          if (p.muted) 'Muted',
                          if (talking) 'Talking',
                          if (!p.isHost && !p.muted && !talking) 'Connected',
                        ].join(' · '),
                      ),
                      trailing: Icon(
                        p.muted
                            ? Icons.mic_off
                            : talking
                                ? Icons.graphic_eq
                                : Icons.mic,
                        color: p.muted
                            ? theme.colorScheme.error
                            : talking
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                      ),
                    );
                  }),
                ],
              ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.roomId,
    required this.hostIp,
    required this.port,
    required this.isHost,
    required this.onCopyInvite,
  });

  final String roomId;
  final String hostIp;
  final int port;
  final bool isHost;
  final VoidCallback onCopyInvite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final joinHint = '$hostIp:$port';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Room $roomId', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            SelectableText(
              'Host: $joinHint',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              isHost
                  ? 'Show the QR above, or share the host IP with guests.'
                  : 'Connected to host over local Wi-Fi.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: hostIp));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Host IP copied')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy IP'),
                ),
                TextButton.icon(
                  onPressed: onCopyInvite,
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Copy invite'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
