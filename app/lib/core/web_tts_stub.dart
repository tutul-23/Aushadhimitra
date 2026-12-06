Future<void> speakInBrowser(
  String text,
  String lang,
  double rate,
  String backendUrl,
) async {}

Future<void> stopInBrowser() async {}

Future<String> getBrowserVoiceLabel(String lang, bool hasBackend) async =>
    'Device TTS';
