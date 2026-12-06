import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('aushadhiScanCamera')
external JSPromise<JSString> _jsScanCamera();

@JS('aushadhiRunOcrOnBytes')
external JSPromise<JSString> _jsRunOcrOnBytes(JSUint8Array bytes);

class WebCameraScanResult {
  final String text;
  final bool cancelled;
  final String? error;

  const WebCameraScanResult({
    this.text = '',
    this.cancelled = false,
    this.error,
  });
}

Future<WebCameraScanResult> scanCameraInBrowser() async {
  final raw = (await _jsScanCamera().toDart).toDart;
  final map = jsonDecode(raw) as Map<String, dynamic>;
  return WebCameraScanResult(
    text: (map['text'] as String?) ?? '',
    cancelled: (map['cancelled'] as bool?) ?? false,
    error: map['error'] as String?,
  );
}

Future<String> runOcrOnBytesInBrowser(Uint8List bytes) async {
  final result = (await _jsRunOcrOnBytes(bytes.toJS).toDart).toDart;
  return result.trim();
}
