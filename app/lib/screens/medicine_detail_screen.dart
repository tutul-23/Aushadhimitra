import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/db_service.dart';
import '../core/my_medicine_list.dart';

class MedicineDetailScreen extends StatefulWidget {
  final String medicineId;
  final String brandDisplay;
  final String lang;
  final DbService dbService;
  final ApiService apiService;
  final MyMedicineList myMedicineList;

  const MedicineDetailScreen({
    super.key,
    required this.medicineId,
    required this.brandDisplay,
    required this.lang,
    required this.dbService,
    required this.apiService,
    required this.myMedicineList,
  });

  @override
  State<MedicineDetailScreen> createState() => _MedicineDetailScreenState();
}

class _MedicineDetailScreenState extends State<MedicineDetailScreen> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res =
          await widget.apiService.explain(widget.medicineId, widget.lang);
      if (mounted) setState(() => _data = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _showSources(List<String> sourceIds) async {
    final sources = await widget.dbService.getSources(sourceIds);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sources'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Source IDs: ${sourceIds.join(", ")}'),
              const SizedBox(height: 8),
              for (final s in sources)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${s["id"]}: ${s["title"]} (${s["publisher"]})\n${s["url"]}',
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections =
        (_data?['sections'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final sourceIds = ((_data?['source_ids'] as List<dynamic>?) ?? [])
        .map((e) => e.toString())
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.brandDisplay),
        actions: [
          if (sourceIds.isNotEmpty)
            TextButton(
              onPressed: () => _showSources(sourceIds),
              child: const Text('Source'),
            ),
          IconButton(
            icon: const Icon(Icons.bookmark_add),
            tooltip: 'Save to My Medicine List',
            onPressed: () async {
              await widget.myMedicineList.add(widget.medicineId);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Saved to My Medicine List')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (kDebugMode && widget.dbService.hasUnverifiedData)
            Container(
              width: double.infinity,
              color: Colors.red,
              padding: const EdgeInsets.all(8),
              child: const Text(
                'UNVERIFIED DATA',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Expanded(
            child: _error != null
                ? Center(child: Text(_error!))
                : _data == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text('Mode: ${_data!["mode"]}'),
                          const SizedBox(height: 12),
                          for (final entry in sections.entries) ...[
                            Text(
                              entry.key.toUpperCase(),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            for (final item in (entry.value as List<dynamic>))
                              Card(
                                child: ListTile(
                                  title: Text(item['text'].toString()),
                                  subtitle: Text(
                                    'source_id: ${item["source_id"]}',
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
          ),
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.all(10),
            child: Text(
              (_data?['disclaimer'] as String?) ?? disclaimerText,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
