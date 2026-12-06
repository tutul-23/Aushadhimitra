import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db_service.dart';
import 'web_tts.dart';

/// Swappable TTS interface (Neural TTS via /tts on Web + local fallback / Android TTS).
abstract class TtsService {
  Future<void> speakDisclaimerOnFirstLaunch({String lang = 'en'});
  Future<void> speak(String text, String lang, {double rate = 0.5});
  Future<void> stop();
  Future<String> activeVoiceLabel(String lang);
}

class FlutterTtsService implements TtsService {
  static const _spokenKey = 'spoken_disclaimer_v1';
  final FlutterTts _tts = FlutterTts();
  final String backendBaseUrl;

  FlutterTtsService({this.backendBaseUrl = ''});

  String _localeFor(String lang) => switch (lang) {
        'hi' => 'hi-IN',
        'kn' => 'kn-IN',
        _ => 'en-IN',
      };

  @override
  Future<void> speakDisclaimerOnFirstLaunch({String lang = 'en'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final alreadySpoken = prefs.getBool(_spokenKey) ?? false;
      if (alreadySpoken) return;
      if (kIsWeb) {
        await prefs.setBool(_spokenKey, true);
        return;
      }
      await _tts.setLanguage(_localeFor(lang));
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.03);
      await _tts.speak(disclaimerText);
      await prefs.setBool(_spokenKey, true);
    } catch (_) {}
  }

  @override
  Future<void> speak(String text, String lang, {double rate = 0.5}) async {
    try {
      if (kIsWeb) {
        await speakInBrowser(text, lang, rate, backendBaseUrl);
        return;
      }
      await _tts.stop();
      await _tts.setLanguage(_localeFor(lang));
      await _tts.setSpeechRate(rate);
      await _tts.setPitch(1.03);
      await _tts.speak(text);
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    try {
      if (kIsWeb) {
        await stopInBrowser();
        return;
      }
      await _tts.stop();
    } catch (_) {}
  }

  @override
  Future<String> activeVoiceLabel(String lang) async {
    if (kIsWeb) {
      try {
        return await getBrowserVoiceLabel(lang, backendBaseUrl.isNotEmpty);
      } catch (_) {}
    }
    return _localeFor(lang);
  }
}
