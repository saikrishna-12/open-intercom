import 'package:flutter_test/flutter_test.dart';
import 'package:open_intercom/services/voice_commands.dart';

void main() {
  test('matches mute and unmute phrases', () {
    expect(
      VoiceCommandService.matchCommand('please mute my intercom'),
      VoiceCommand.mute,
    );
    expect(
      VoiceCommandService.matchCommand('unmute my intercom now'),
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
