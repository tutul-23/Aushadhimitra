import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/db_service.dart';
import '../core/my_medicine_list.dart';

class MyMedicinesScreen extends StatefulWidget {
  final DbService dbService;
  final MyMedicineList myMedicineList;
  final String lang;

  const MyMedicinesScreen({
    super.key,
    required this.dbService,
    required this.myMedicineList,
    required this.lang,
  });

  @override
  State<MyMedicinesScreen> createState() => _MyMedicinesScreenState();
}

class _MyMedicinesScreenState extends State<MyMedicinesScreen> {
  List<String> _medIds = [];
  List<Map<String, dynamic>> _interactions = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final ids = await widget.myMedicineList.load();
    final interactions = await widget.dbService.findInteractions(ids);
    if (mounted) {
      setState(() {
        _medIds = ids;
        _interactions = interactions;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Medicine List')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Saved on-device only',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 8),
          for (final id in _medIds)
            ListTile(
              title: Text(id),
              trailing: IconButton(
                icon: const Icon(Icons.delete),
                onPressed: () async {
                  await widget.myMedicineList.remove(id);
                  await _refresh();
                },
              ),
            ),
          const Divider(),
          Text(
            'Interactions (${_interactions.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final inter in _interactions)
            Card(
              color: inter['severity'] == 'major'
                  ? Colors.red.shade50
                  : Colors.orange.shade50,
              child: ListTile(
                title: Text(
                  '${inter["molecule_a"]} + ${inter["molecule_b"]} (${inter["severity"]})',
                ),
                subtitle: Text(
                  (jsonDecode(inter['advice_json'] as String)[widget.lang] ??
                          jsonDecode(inter['advice_json'] as String)['en'])['text']
                      .toString(),
                ),
              ),
            ),
          const SizedBox(height: 16),
          const Text(
            disclaimerText,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
