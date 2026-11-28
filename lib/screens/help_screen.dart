import 'package:material_ui/material_ui.dart';

import '../services/voice_commands.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text('How to use OpenIntercom', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Talk between phones on the same Wi‑Fi or hotspot — no internet required.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          const _HelpStep(
            number: '1',
            title: 'Connect to the same network',
            body:
                'Turn on a portable hotspot (or join the same Wi‑Fi). Every phone must be on that network. Disable client isolation / AP isolation on the hotspot if phones cannot see each other.',
          ),
          const _HelpStep(
            number: '2',
            title: 'Create a room (host)',
            body:
                'On one phone, enter your name and tap Create room. That phone becomes the host and shows a QR code plus its IP address.',
          ),
          const _HelpStep(
            number: '3',
            title: 'Join the room (guests)',
            body:
                'On other phones: Scan QR to join, or type the host IP and tap Join with IP. Use Cancel next to the IP field if you need to abort a join.',
          ),
          const _HelpStep(
            number: '4',
            title: 'Allow microphone',
            body:
                'When asked, allow microphone access. The status chip shows Live when voice is connected.',
          ),
          const _HelpStep(
            number: '5',
            title: 'Talk',
            body:
                'Full duplex: speak freely (mute if needed).\nPush to talk (PTT): hold Hold to talk to transmit; release to listen only.\nOnly the host can switch modes for the whole room.',
          ),
          const _HelpStep(
            number: '6',
            title: 'Improve audio',
            body:
                'Open Mic calibration from the home screen. Pick Quiet / Normal / Noisy, or run the guided calibration (silence, then speak) to reduce noise and tune suppression.',
          ),
          const SizedBox(height: 28),
          Text('Voice commands', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'In a room, tap Voice command, wait for “Listening…”, then say a phrase clearly. Recognition runs on-device when the phone supports it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          ...VoiceCommandX.supported.map(
            (cmd) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.record_voice_over),
                title: Text('“${cmd.phrase}”'),
                subtitle: Text(cmd.meaning),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tips: say “mute my intercom”, “unmute my intercom”, “switch to walkie-talkie”, or “switch to full duplex”. Mode changes from voice may require host privileges for the whole room.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          Text('Troubleshooting', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          const _Bullet(
            'No Wi‑Fi IP: connect to hotspot first, then tap refresh.',
          ),
          const _Bullet(
            'Can join but no voice: allow mic, check Live chip, force-close and reopen the app on both phones.',
          ),
          const _Bullet(
            'Echo/noise: run Mic calibration → Noisy area, prefer PTT outdoors, use earbuds when possible.',
          ),
          const _Bullet(
            'Voice commands not heard: tap Voice command again, speak closer to the phone, use English phrases from the list above.',
          ),
        ],
      ),
    );
  }
}

class _HelpStep extends StatelessWidget {
  const _HelpStep({
    required this.number,
    required this.title,
    required this.body,
  });

  final String number;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            child: Text(number, style: const TextStyle(fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  '),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
