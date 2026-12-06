import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/db_service.dart';
import '../core/matcher.dart';

/// Debug-only screen: runs images from /eval/images through OCR + matcher
/// and writes eval_results.csv: image,top1,top2,top3,score1,score2,score3,action
class BatchEvalScreen extends StatefulWidget {
  final DbService dbService;

  const BatchEvalScreen({super.key, required this.dbService});

  @override
  State<BatchEvalScreen> createState() => _BatchEvalScreenState();
}

class _BatchEvalScreenState extends State<BatchEvalScreen> {
  final TextEditingController _dirController =
      TextEditingController(text: '/eval/images');
  String _status = 'Ready';

  Future<void> _runBatchEval() async {
    if (kIsWeb) {
      setState(
        () => _status =
            'Batch eval with local image files is only supported on Android/iOS.',
      );
      return;
    }
    setState(() => _status = 'Running...');
    try {
      final imageDir = Directory(_dirController.text.trim());
      if (!await imageDir.exists()) {
        setState(() => _status = 'Directory not found: ${imageDir.path}');
        return;
      }

      final configRaw =
          await rootBundle.loadString('assets/matcher_config.json');
      final config = MatcherConfig.fromJson(configRaw);
      final brands = await widget.dbService.loadBrands();
      final recognizer = TextRecognizer();

      final rows = <String>[
        'image,top1,top2,top3,score1,score2,score3,action',
      ];

      final files = imageDir
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'\.(jpg|jpeg|png)$', caseSensitive: false)
              .hasMatch(f.path))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      for (final file in files) {
        final recognized =
            await recognizer.processImage(InputImage.fromFilePath(file.path));
        final result = matchQuery(recognized.text, brands, config);
        final c = result.candidates;
        String idAt(int i) => i < c.length ? c[i].medicineId : '';
        String scoreAt(int i) =>
            i < c.length ? c[i].score.toStringAsFixed(4) : '';
        rows.add(
          '${p.basename(file.path)},${idAt(0)},${idAt(1)},${idAt(2)},'
          '${scoreAt(0)},${scoreAt(1)},${scoreAt(2)},${result.action}',
        );
      }

      await recognizer.close();
      final outDir = await getApplicationDocumentsDirectory();
      final outFile = File(p.join(outDir.path, 'eval_results.csv'));
      await outFile.writeAsString(rows.join('\n'));
      setState(
        () => _status = 'Wrote ${files.length} rows to ${outFile.path}',
      );
    } catch (e) {
      setState(() => _status = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Batch Eval (Debug)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _dirController,
              decoration: const InputDecoration(
                labelText: 'Images directory',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _runBatchEval,
              child: const Text('Run Batch Eval'),
            ),
            const SizedBox(height: 12),
            Text(_status),
          ],
        ),
      ),
    );
  }
}
