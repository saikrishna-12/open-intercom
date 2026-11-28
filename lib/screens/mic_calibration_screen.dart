import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/audio_profile.dart';
import '../services/audio_settings_store.dart';
import '../services/voice_commands.dart';

class MicCalibrationScreen extends StatefulWidget {
  const MicCalibrationScreen({super.key});

  @override
  State<MicCalibrationScreen> createState() => _MicCalibrationScreenState();
}

class _MicCalibrationScreenState extends State<MicCalibrationScreen> {
  final _store = AudioSettingsStore();
  AudioProfile _profile = const AudioProfile();
  bool _loading = true;
  bool _running = false;
  String _status = 'Choose a profile or run guided calibration.';
  double _level = 0;
  double? _noiseFloor;
  double? _speechPeak;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final profile = await _store.load();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _loading = false;
      _noiseFloor = profile.noiseFloorDb;
      _speechPeak = profile.speechPeakDb;
      if (profile.calibratedAt != null) {
        _status =
            'Last calibrated ${_formatTime(profile.calibratedAt!)} · ${profile.noise.label}';
      }
    });
  }

  String _formatTime(DateTime t) {
    final local = t.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _save(AudioProfile profile) async {
    await _store.save(profile);
    if (!mounted) return;
    setState(() => _profile = profile);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved: ${profile.noise.label}')),
    );
  }

  Future<void> _selectPreset(NoiseProfile noise) async {
    final next = _profile.copyWith(
      noise: noise,
      highpassFilter: noise != NoiseProfile.quiet,
      typingNoiseDetection: noise == NoiseProfile.noisy,
      calibratedAt: DateTime.now(),
    );
    await _save(next);
    setState(() => _status = 'Applied ${noise.label} noise profile.');
  }

  Future<void> _runCalibration() async {
    if (_running) return;
    setState(() {
      _running = true;
      _status = 'Stay silent… measuring noise floor';
      _noiseFloor = null;
      _speechPeak = null;
      _level = 0;
    });

    final voice = VoiceCommandService(
      onCommand: (_) {},
      onStatus: (s) {
        if (mounted && _running) setState(() => _status = s);
      },
    );

    try {
      final ok = await voice.init();
      if (!ok) {
        setState(() {
          _status =
              'Speech meter unavailable. Pick Quiet / Normal / Noisy manually.';
          _running = false;
        });
        return;
      }

      final quietSamples = <double>[];
      await voice.listenLevels(
        duration: const Duration(seconds: 2),
        onSample: (level) {
          quietSamples.add(level);
          if (mounted) setState(() => _level = level);
        },
      );
      final noiseFloor = quietSamples.isEmpty
          ? 0.0
          : quietSamples.reduce((a, b) => a + b) / quietSamples.length;

      if (!mounted) return;
      setState(() {
        _noiseFloor = noiseFloor;
        _status = 'Now speak normally: “testing one two three”';
      });

      final speechSamples = <double>[];
      await voice.listenLevels(
        duration: const Duration(seconds: 3),
        onSample: (level) {
          speechSamples.add(level);
          if (mounted) setState(() => _level = level);
        },
      );
      final speechPeak = speechSamples.isEmpty
          ? noiseFloor
          : speechSamples.reduce(math.max);

      final profile = AudioProfile.fromCalibration(
        noiseFloor: noiseFloor,
        speechPeak: speechPeak,
      );
      await _save(profile);
      if (!mounted) return;
      setState(() {
        _speechPeak = speechPeak;
        _status =
            'Calibration done → ${profile.noise.label}. Noise ${noiseFloor.toStringAsFixed(0)}, speech ${speechPeak.toStringAsFixed(0)}.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Calibration failed: $e');
      }
    } finally {
      await voice.dispose();
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mic calibration')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Reduce noise & improve clarity',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Profiles tune echo cancellation, noise suppression, and filters used for live intercom audio.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                ...NoiseProfile.values.map((noise) {
                  final selected = _profile.noise == noise;
                  return Card(
                    child: ListTile(
                      selected: selected,
                      leading: Icon(
                        selected ? Icons.check_circle : Icons.circle_outlined,
                      ),
                      title: Text(noise.label),
                      subtitle: Text(noise.description),
                      onTap: _running ? null : () => _selectPreset(noise),
                    ),
                  );
                }),
                const SizedBox(height: 20),
                Text('Guided calibration', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '1) Stay silent for 2 seconds\n2) Speak for 3 seconds\nThe app picks Quiet / Normal / Noisy from your mic levels.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: (_level.clamp(0, 60)) / 60,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 8),
                Text(_status),
                if (_noiseFloor != null || _speechPeak != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (_noiseFloor != null)
                        'Noise floor: ${_noiseFloor!.toStringAsFixed(1)}',
                      if (_speechPeak != null)
                        'Speech peak: ${_speechPeak!.toStringAsFixed(1)}',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _running ? null : _runCalibration,
                  icon: const Icon(Icons.graphic_eq),
                  label: Text(_running ? 'Calibrating…' : 'Run calibration'),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Echo cancellation'),
                  value: _profile.echoCancellation,
                  onChanged: _running
                      ? null
                      : (v) => _save(_profile.copyWith(echoCancellation: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Noise suppression'),
                  value: _profile.noiseSuppression,
                  onChanged: _running
                      ? null
                      : (v) => _save(_profile.copyWith(noiseSuppression: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto gain control'),
                  value: _profile.autoGainControl,
                  onChanged: _running
                      ? null
                      : (v) => _save(_profile.copyWith(autoGainControl: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('High-pass filter'),
                  subtitle: const Text('Cuts rumble / wind rumble'),
                  value: _profile.highpassFilter,
                  onChanged: _running
                      ? null
                      : (v) => _save(_profile.copyWith(highpassFilter: v)),
                ),
              ],
            ),
    );
  }
}
