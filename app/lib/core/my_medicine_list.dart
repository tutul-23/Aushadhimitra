import 'package:shared_preferences/shared_preferences.dart';

/// On-device only My Medicine List (R5: no accounts, no PII, no backend sync).
class MyMedicineList {
  static const _key = 'my_medicine_ids_v1';

  Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? <String>[];
  }

  Future<void> add(String medicineId) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList(_key) ?? <String>[];
    if (!current.contains(medicineId)) {
      current.add(medicineId);
      await prefs.setStringList(_key, current);
    }
  }

  Future<void> remove(String medicineId) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList(_key) ?? <String>[];
    current.remove(medicineId);
    await prefs.setStringList(_key, current);
  }
}
