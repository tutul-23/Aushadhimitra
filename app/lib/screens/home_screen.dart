import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_service.dart';
import '../core/db_service.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import 'batch_eval_screen.dart';
import 'confirm_medicine_screen.dart';
import 'my_medicines_screen.dart';

class HomeScreen extends StatefulWidget {
  final DbService dbService;
  final ApiService apiService;
  final MyMedicineList myMedicineList;

  const HomeScreen({
    super.key,
    required this.dbService,
    required this.apiService,
    required this.myMedicineList,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _queryController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  String _lang = 'en';
  bool _busy = false;

  Future<void> _scanImage() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'On-device camera OCR is available on Android/iOS. Enter a brand name above on web.',
          ),
        ),
      );
      return;
    }
    final picked = await _picker.pickImage(source: ImageSource.camera);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      // R5: Photo never leaves device; OCR runs locally.
      final recognizer = TextRecognizer();
      final recognized =
          await recognizer.processImage(InputImage.fromFilePath(picked.path));
      await recognizer.close();
      _queryController.text = recognized.text.trim();
      await _runMatch(_queryController.text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runMatch(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final configRaw =
          await rootBundle.loadString('assets/matcher_config.json');
      final config = MatcherConfig.fromJson(configRaw);
      final brands = await widget.dbService.loadBrands();
      final result = matchQuery(query, brands, config);

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ConfirmMedicineScreen(
            query: query,
            result: result,
            lang: _lang,
            dbService: widget.dbService,
            apiService: widget.apiService,
            myMedicineList: widget.myMedicineList,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AushadhiMitra'),
        actions: [
          DropdownButton<String>(
            value: _lang,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'en', child: Text('EN')),
              DropdownMenuItem(value: 'kn', child: Text('KN')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _lang = v);
            },
          ),
          IconButton(
            icon: const Icon(Icons.medication),
            tooltip: 'My Medicine List',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MyMedicinesScreen(
                    dbService: widget.dbService,
                    myMedicineList: widget.myMedicineList,
                    lang: _lang,
                  ),
                ),
              );
            },
          ),
          if (kDebugMode)
            IconButton(
              icon: const Icon(Icons.science),
              tooltip: 'Batch eval',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => BatchEvalScreen(dbService: widget.dbService),
                  ),
                );
              },
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _queryController,
              decoration: const InputDecoration(
                labelText: 'Enter medicine brand name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _busy ? null : () => _runMatch(_queryController.text),
              icon: const Icon(Icons.search),
              label: const Text('Find Medicine'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _scanImage,
              icon: const Icon(Icons.camera_alt),
              label: const Text('Scan Label (On-Device)'),
            ),
            const Spacer(),
            const Text(
              disclaimerText,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
