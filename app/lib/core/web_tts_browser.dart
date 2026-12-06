import 'dart:js_interop';

@JS('aushadhiSpeak')
external JSPromise<JSAny?> _jsSpeak(
  JSString text,
  JSString lang,
  JSNumber rate,
  JSString backendUrl,
);

@JS('aushadhiStopSpeech')
external void _jsStopSpeech();

@JS('aushadhiGetVoiceLabel')
external JSPromise<JSString> _jsGetVoiceLabel(
  JSString lang,
  JSBoolean hasBackend,
);

Future<void> speakInBrowser(
  String text,
  String lang,
  double rate,
  String backendUrl,
) async {
  await _jsSpeak(text.toJS, lang.toJS, rate.toJS, backendUrl.toJS).toDart;
}

Future<void> stopInBrowser() async {
  _jsStopSpeech();
}

Future<String> getBrowserVoiceLabel(String lang, bool hasBackend) async {
  return (await _jsGetVoiceLabel(lang.toJS, hasBackend.toJS).toDart).toDart;
}
