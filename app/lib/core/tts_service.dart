import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db_service.dart';

class TtsService {
  static const _spokenKey = 'spoken_disclaimer_v1';
  final FlutterTts _tts = FlutterTts();

  Future<void> speakDisclaimerOnFirstLaunch() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final alreadySpoken = prefs.getBool(_spokenKey) ?? false;
      if (alreadySpoken) return;

      await _tts.setLanguage('en-IN');
      await _tts.speak(disclaimerText);
      await prefs.setBool(_spokenKey, true);
    } catch (_) {
      // Ignore TTS failures (e.g., browser autoplay restrictions on web).
    }
  }
}
