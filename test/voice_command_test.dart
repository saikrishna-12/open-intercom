import 'package:flutter_test/flutter_test.dart';
import 'package:near_talk/services/voice_commands.dart';

void main() {
  test('matches mute and unmute phrases', () {
    expect(
      VoiceCommandService.matchCommand('please mute my mic'),
      VoiceCommand.mute,
    );
    expect(
      VoiceCommandService.matchCommand('unmute my mic now'),
      VoiceCommand.unmute,
    );
  });

  test('matches mode phrases', () {
    expect(
      VoiceCommandService.matchCommand('switch to walkie-talkie'),
      VoiceCommand.pushToTalk,
    );
    expect(
      VoiceCommandService.matchCommand('switch to full duplex'),
      VoiceCommand.fullDuplex,
    );
  });
}
