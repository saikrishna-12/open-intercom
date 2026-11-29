import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

enum VoiceCommand {
  mute,
  unmute,
  fullDuplex,
  pushToTalk,
  leaveRoom,
  endRoom,
  help,
}

extension VoiceCommandX on VoiceCommand {
  String get phrase => switch (this) {
    VoiceCommand.mute => 'Mute my mic',
    VoiceCommand.unmute => 'Unmute my mic',
    VoiceCommand.fullDuplex => 'Switch to full duplex',
    VoiceCommand.pushToTalk => 'Switch to walkie-talkie',
    VoiceCommand.leaveRoom => 'Leave room',
    VoiceCommand.endRoom => 'End room',
    VoiceCommand.help => 'Show help',
  };

  String get meaning => switch (this) {
    VoiceCommand.mute => 'Turns your microphone off',
    VoiceCommand.unmute => 'Turns your microphone on',
    VoiceCommand.fullDuplex => 'Open mic both ways (host can also change this)',
    VoiceCommand.pushToTalk => 'Push-to-talk / walkie-talkie mode',
    VoiceCommand.leaveRoom => 'Leaves the current room (guests)',
    VoiceCommand.endRoom => 'Ends the room for everyone (host)',
    VoiceCommand.help => 'Opens the help screen',
  };

  static const supported = VoiceCommand.values;
}

typedef VoiceCommandHandler = void Function(VoiceCommand command);
typedef VoiceStatusHandler = void Function(String status);
typedef VoiceLevelHandler = void Function(double level);

/// On-device speech recognition for NearTalk control phrases.
class VoiceCommandService {
  VoiceCommandService({
    required this.onCommand,
    this.onStatus,
    this.onLevel,
  });

  final VoiceCommandHandler onCommand;
  final VoiceStatusHandler? onStatus;
  final VoiceLevelHandler? onLevel;

  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  bool _listening = false;

  bool get isListening => _listening;
  bool get isReady => _ready;

  Future<bool> init() async {
    _ready = await _speech.initialize(
      onError: (e) => onStatus?.call('Speech error: ${e.errorMsg}'),
      onStatus: (s) {
        if (s == 'notListening' || s == 'done') {
          _listening = false;
        }
        onStatus?.call(s);
      },
    );
    return _ready;
  }

  Future<void> listenForCommand({
    Duration listenFor = const Duration(seconds: 6),
  }) async {
    if (!_ready) {
      final ok = await init();
      if (!ok) {
        onStatus?.call('Speech recognition unavailable on this device');
        return;
      }
    }
    if (_listening) {
      await stop();
    }
    _listening = true;
    onStatus?.call('Listening… say a command');
    await _speech.listen(
      onSoundLevelChange: (level) => onLevel?.call(level),
      listenOptions: SpeechListenOptions(
        listenFor: listenFor,
        pauseFor: const Duration(seconds: 2),
        partialResults: true,
        localeId: 'en_US',
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
        onDevice: true,
        contextualPhrases: [
          for (final c in VoiceCommandX.supported) c.phrase,
        ],
      ),
      onResult: (result) {
        final text = result.recognizedWords.trim();
        if (text.isEmpty) return;
        onStatus?.call(text);
        final command = matchCommand(text);
        if (command != null && result.finalResult) {
          onCommand(command);
          unawaited(stop());
        }
      },
    );
  }

  /// Samples mic level without requiring a final transcript.
  Future<void> listenLevels({
    required Duration duration,
    required void Function(double level) onSample,
  }) async {
    if (!_ready) {
      final ok = await init();
      if (!ok) return;
    }
    if (_listening) await stop();
    _listening = true;
    final end = DateTime.now().add(duration);
    await _speech.listen(
      onSoundLevelChange: (level) {
        onSample(level);
        onLevel?.call(level);
        if (DateTime.now().isAfter(end)) {
          unawaited(stop());
        }
      },
      listenOptions: SpeechListenOptions(
        listenFor: duration,
        pauseFor: duration,
        partialResults: true,
        localeId: 'en_US',
        listenMode: ListenMode.dictation,
        onDevice: true,
      ),
      onResult: (_) {},
    );
    await Future<void>.delayed(duration + const Duration(milliseconds: 200));
    await stop();
  }

  Future<void> stop() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
    _listening = false;
  }

  Future<void> dispose() async {
    await stop();
    await _speech.cancel();
  }

  static VoiceCommand? matchCommand(String raw) {
    final text = raw.toLowerCase().replaceAll(RegExp(r'[^\w\s]'), ' ');
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    bool has(String a) => compact.contains(a);

    if (has('unmute') ||
        has('un mute') ||
        has('open mic') ||
        has('mic on') ||
        has('unmute near talk') ||
        has('unmute neartalk')) {
      return VoiceCommand.unmute;
    }
    if (has('mute') ||
        has('mic off') ||
        has('microphone off') ||
        has('mute near talk') ||
        has('mute neartalk')) {
      return VoiceCommand.mute;
    }
    if (has('full duplex') || has('full-duplex') || has('hands free') || has('hands-free')) {
      return VoiceCommand.fullDuplex;
    }
    if (has('walkie') ||
        has('push to talk') ||
        has('push-to-talk') ||
        has('ptt')) {
      return VoiceCommand.pushToTalk;
    }
    if (has('end room') ||
        has('close room') ||
        has('stop near talk') ||
        has('stop neartalk')) {
      return VoiceCommand.endRoom;
    }
    if (has('leave') || has('disconnect') || has('exit room')) {
      return VoiceCommand.leaveRoom;
    }
    if (has('help') || has('commands')) {
      return VoiceCommand.help;
    }
    return null;
  }
}
