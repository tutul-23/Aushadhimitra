import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/api_service.dart';
import 'core/db_service.dart';
import 'core/my_medicine_list.dart';
import 'core/tts_service.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AushadhiMitraApp());
}

class AushadhiMitraApp extends StatefulWidget {
  const AushadhiMitraApp({super.key});

  @override
  State<AushadhiMitraApp> createState() => _AushadhiMitraAppState();
}

class _AushadhiMitraAppState extends State<AushadhiMitraApp> {
  final DbService _dbService = DbService();
  late final ApiService _apiService;
  final MyMedicineList _myMedicineList = MyMedicineList();
  final TtsService _ttsService = TtsService();

  @override
  void initState() {
    super.initState();
    const envUrl = String.fromEnvironment('BACKEND_URL');
    final defaultBaseUrl = (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
    _apiService = ApiService(
      baseUrl: envUrl.isNotEmpty ? envUrl : defaultBaseUrl,
      dbService: _dbService,
    );
    _ttsService.speakDisclaimerOnFirstLaunch();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AushadhiMitra',
      debugShowCheckedModeBanner: kDebugMode,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: HomeScreen(
        dbService: _dbService,
        apiService: _apiService,
        myMedicineList: _myMedicineList,
      ),
    );
  }
}
