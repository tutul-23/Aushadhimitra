import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'matcher.dart';
import 'ocr_extractor.dart';
import 'web_ocr.dart';

/// Result of scanning a single photo entirely on-device (R5).
class ScannedPhotoResult {
  final String label;
  final Uint8List? previewBytes;
  final String rawText;
  final List<MatchResult> matches;
  final String? error;

  const ScannedPhotoResult({
    required this.label,
    this.previewBytes,
    required this.rawText,
    required this.matches,
    this.error,
  });
}

/// Runs on-device OCR + multi-medicine matching for one or more picked photos.
/// Photos never leave the device (R5): Web uses Tesseract.js, mobile uses ML Kit.
Future<List<ScannedPhotoResult>> scanPickedPhotos({
  required List<XFile> files,
  required List<BrandRow> brands,
  required MatcherConfig config,
  int startIndex = 1,
  void Function(String message)? onProgress,
}) async {
  if (files.isEmpty) return [];

  final results = <ScannedPhotoResult>[];
  TextRecognizer? recognizer;

  try {
    if (!kIsWeb) {
      recognizer = TextRecognizer();
    }

    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final photoNum = startIndex + i;
      final defaultLabel = 'Photo $photoNum';
      final label = file.name.trim().isNotEmpty ? file.name.trim() : defaultLabel;

      onProgress?.call(
        files.length == 1
            ? (kIsWeb
                ? 'Pre-processing & reading strip photo in browser...'
                : 'Reading medicine label on-device...')
            : 'Scanning photo ${i + 1} of ${files.length} on-device...',
      );

      Uint8List? bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        // Preview bytes are optional; OCR on mobile can still use file.path.
      }

      try {
        String rawText = '';
        if (kIsWeb) {
          if (bytes == null || bytes.isEmpty) {
            results.add(
              ScannedPhotoResult(
                label: label,
                previewBytes: bytes,
                rawText: '',
                matches: const [],
                error: 'Could not read image bytes.',
              ),
            );
            continue;
          }
          rawText = (await runOcrOnBytesInBrowser(bytes)).trim();
        } else {
          final recognized =
              await recognizer!.processImage(InputImage.fromFilePath(file.path));
          rawText = recognized.text.trim();
        }

        if (rawText.isEmpty) {
          results.add(
            ScannedPhotoResult(
              label: label,
              previewBytes: bytes,
              rawText: '',
              matches: const [],
            ),
          );
          continue;
        }

        final matches = matchAllMedicinesInOcrText(rawText, brands, config);
        results.add(
          ScannedPhotoResult(
            label: label,
            previewBytes: bytes,
            rawText: rawText,
            matches: matches,
          ),
        );
      } catch (e) {
        results.add(
          ScannedPhotoResult(
            label: label,
            previewBytes: bytes,
            rawText: '',
            matches: const [],
            error: e.toString(),
          ),
        );
      }
    }
  } finally {
    if (recognizer != null) {
      await recognizer.close();
    }
  }

  return results;
}
