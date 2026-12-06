import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api_service.dart';
import 'core/db_service.dart';
import 'core/my_medicine_list.dart';
import 'core/tts_service.dart';
import 'screens/home_screen.dart';
import 'widgets/app_shell.dart';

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
  static const _langPrefKey = 'selected_lang_v1';

  final DbService _dbService = DbService();
  late final ExplainClient _explainClient;
  final MyMedicineList _myMedicineList = MyMedicineList();
  late final TtsService _ttsService;
  String _lang = 'en';

  @override
  void initState() {
    super.initState();
    const envUrl = String.fromEnvironment('BACKEND_URL');
    final defaultBaseUrl =
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            ? 'http://10.0.2.2:8000'
            : 'http://127.0.0.1:8000';
    final resolvedBaseUrl = envUrl.isNotEmpty ? envUrl : defaultBaseUrl;
    _explainClient = ApiService(
      baseUrl: resolvedBaseUrl,
      dbService: _dbService,
    );
    _ttsService = FlutterTtsService(backendBaseUrl: resolvedBaseUrl);
    _loadLangAndDisclaimer();
  }

  Future<void> _loadLangAndDisclaimer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_langPrefKey);
      if (saved == 'en' || saved == 'hi' || saved == 'kn') {
        if (mounted) setState(() => _lang = saved!);
      }
    } catch (_) {}
    await _ttsService.speakDisclaimerOnFirstLaunch(lang: _lang);
  }

  Future<void> _setLang(String lang) async {
    setState(() => _lang = lang);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langPrefKey, lang);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      surface: AppColors.surface,
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'AushadhiMitra',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: AppColors.canvas,
        useMaterial3: true,
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.3,
          ),
          titleLarge: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
          titleMedium: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
          bodyLarge: TextStyle(
            fontSize: 20,
            height: 1.45,
            color: AppColors.ink,
          ),
          bodyMedium: TextStyle(
            fontSize: 18,
            height: 1.4,
            color: AppColors.ink,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(56, 56),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            elevation: 0,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.border, width: 1.5),
            minimumSize: const Size(56, 56),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      home: HomeScreen(
        lang: _lang,
        onLangChanged: _setLang,
        dbService: _dbService,
        explainClient: _explainClient,
        myMedicineList: _myMedicineList,
        ttsService: _ttsService,
      ),
    );
  }
}
