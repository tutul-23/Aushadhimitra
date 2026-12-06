import 'dart:typed_data';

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
  return const WebCameraScanResult(
    cancelled: true,
    error: 'Browser OCR is only active on Flutter Web.',
  );
}

Future<String> runOcrOnBytesInBrowser(Uint8List bytes) async {
  return '';
}
