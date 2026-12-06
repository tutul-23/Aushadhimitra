import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/db_service.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import 'medicine_detail_screen.dart';

/// R6: User must always confirm the matched medicine. No auto-accept.
class ConfirmMedicineScreen extends StatelessWidget {
  final String query;
  final MatchResult result;
  final String lang;
  final DbService dbService;
  final ApiService apiService;
  final MyMedicineList myMedicineList;

  const ConfirmMedicineScreen({
    super.key,
    required this.query,
    required this.result,
    required this.lang,
    required this.dbService,
    required this.apiService,
    required this.myMedicineList,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Medicine')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Query: "$query"'),
            const SizedBox(height: 12),
            if (result.action == 'not_found' || result.candidates.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No matching medicine found in database.'),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: result.candidates.length,
                  itemBuilder: (context, index) {
                    final c = result.candidates[index];
                    return Card(
                      child: ListTile(
                        title: Text(c.matchedBrand),
                        subtitle: Text(
                          'ID: ${c.medicineId} • Score: ${c.score.toStringAsFixed(3)}',
                        ),
                        trailing: ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MedicineDetailScreen(
                                  medicineId: c.medicineId,
                                  brandDisplay: c.matchedBrand,
                                  lang: lang,
                                  dbService: dbService,
                                  apiService: apiService,
                                  myMedicineList: myMedicineList,
                                ),
                              ),
                            );
                          },
                          child: const Text('Confirm'),
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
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
