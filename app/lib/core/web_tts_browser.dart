import 'dart:js_interop';

@JS('aushadhiSpeak')
external JSPromise<JSAny?> _jsSpeak(
  JSString text,
  JSString lang,
  JSNumber rate,
);

@JS('aushadhiStopSpeech')
external void _jsStopSpeech();

@JS('aushadhiGetVoiceLabel')
external JSPromise<JSString> _jsGetVoiceLabel(JSString lang);

Future<void> speakInBrowser(String text, String lang, double rate) async {
  await _jsSpeak(text.toJS, lang.toJS, rate.toJS).toDart;
}

Future<void> stopInBrowser() async {
  _jsStopSpeech();
}

Future<String> getBrowserVoiceLabel(String lang) async {
  return (await _jsGetVoiceLabel(lang.toJS).toDart).toDart;
}
