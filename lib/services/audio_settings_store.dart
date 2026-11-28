import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/audio_profile.dart';

class AudioSettingsStore {
  static const _key = 'audio_profile_v1';

  Future<AudioProfile> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const AudioProfile();
    try {
      return AudioProfile.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AudioProfile();
    }
  }

  Future<void> save(AudioProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(profile.toJson()));
  }
}
