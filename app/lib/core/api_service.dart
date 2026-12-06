import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'db_service.dart';

/// Interface for retrieving simplified medicine guidance (online or mocked).
abstract class ExplainClient {
  Future<Map<String, dynamic>> explain(String medicineId, String lang);
}

/// Sends only {medicine_id, lang} with 8s timeout; falls back to on-device template mode.
class ApiService implements ExplainClient {
  final String baseUrl;
  final DbService dbService;

  ApiService({
    required this.baseUrl,
    required this.dbService,
  });

  @override
  Future<Map<String, dynamic>> explain(String medicineId, String lang) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/explain'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'medicine_id': medicineId, 'lang': lang}),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {
      // Timeout, offline, or backend error -> fall back to on-device template.
    }

    final fallback = await dbService.buildTemplateExplain(medicineId, lang);
    if (fallback == null) {
      throw StateError('Medicine $medicineId not found in local database');
    }
    return fallback;
  }
}

/// Mock ExplainClient for offline widget/unit tests using explain_examples.json fixtures.
class MockExplainClient implements ExplainClient {
  final Map<String, Map<String, dynamic>> fixtures;

  MockExplainClient(this.fixtures);

  @override
  Future<Map<String, dynamic>> explain(String medicineId, String lang) async {
    for (final entry in fixtures.values) {
      if (entry['medicine_id'] == medicineId && entry['lang'] == lang) {
        return entry;
      }
    }
    throw StateError('No mock explain fixture for $medicineId ($lang)');
  }
}
