import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import '../core/ocr_extractor.dart';
import '../core/photo_scanner.dart';
import '../core/tts_service.dart';
import '../core/web_ocr.dart';
import '../widgets/app_shell.dart';
import 'batch_eval_screen.dart';
import 'confirm_medicine_screen.dart';
import 'dataset_catalog_screen.dart';
import 'multi_photo_results_screen.dart';
import 'my_medicines_screen.dart';

class HomeScreen extends StatefulWidget {
  final String lang;
  final ValueChanged<String> onLangChanged;
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;

  const HomeScreen({
    super.key,
    required this.lang,
    required this.onLangChanged,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Map<String, String> _categoryKeyMap = {
    'All': 'cat_all',
    'Fever & Pain': 'cat_fever',
    'Heart & BP': 'cat_heart',
    'Diabetes': 'cat_diabetes',
    'Antibiotics & Gastro': 'cat_abx',
  };

  static const Map<String, List<String>> _categories = {
    'All': [
      'Dolo 500 Tablet',
      'Azithral Tablet',
      'Glycomet Tablet',
      'Atorva Tablet',
      'Stamlo 5 Tablet',
      'Telma 40 Tablet',
      'PAN 40 Tablet',
      'Omez Capsule',
      'Ecosprin 75 Tablet',
      'Warfarin',
      'Sildenafil',
      'Fluconazole',
    ],
    'Fever & Pain': [
      'Dolo 500 Tablet',
      'Dolo 650 Tablet',
      'Brufen',
      'Voveran',
      'Ecosprin 75 Tablet',
    ],
    'Heart & BP': [
      'Atorva Tablet',
      'Stamlo 5 Tablet',
      'Telma 40 Tablet',
      'Ecosprin 75 Tablet',
      'Warfarin',
      'Losartan',
    ],
    'Diabetes': [
      'Glycomet Tablet',
      'Metformin',
      'Glimepiride',
      'Sitagliptin',
    ],
    'Antibiotics & Gastro': [
      'Azithral Tablet',
      'Moxcon Capsule',
      'PAN 40 Tablet',
      'Omez Capsule',
      'Fluconazole',
      'Ciprofloxacin',
    ],
  };

  final TextEditingController _queryController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ImagePicker _picker = ImagePicker();

  bool _busy = false;
  String? _busyMessage;
  String _selectedCategory = 'All';
  int _savedCount = 0;
  List<BrandRow> _allBrands = [];
  Map<String, BrandRow> _brandByLower = {};
  Map<String, Map<String, dynamic>> _featuredMeta = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _queryController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    try {
      final brands = await widget.dbService.loadBrands();
      final saved = await widget.myMedicineList.load();
      final byLower = {
        for (final b in brands) b.brandDisplay.toLowerCase(): b,
      };
      final featuredIds = <String>{};
      for (final list in _categories.values) {
        for (final name in list) {
          final b = byLower[name.toLowerCase()];
          if (b != null) featuredIds.add(b.medicineId);
        }
      }
      final meta = await widget.dbService.getMedicinesByIds(
        featuredIds.isNotEmpty
            ? featuredIds.toList()
            : brands.take(12).map((b) => b.medicineId).toList(),
      );
      if (!mounted) return;
      setState(() {
        _allBrands = brands;
        _brandByLower = byLower;
        _featuredMeta = meta;
        _savedCount = saved.length;
      });
    } catch (_) {}
  }

  List<BrandRow> _visibleFeaturedBrands() {
    final wanted = _categories[_selectedCategory] ?? const <String>[];
    final items = <BrandRow>[];
    final seen = <String>{};
    for (final name in wanted) {
      final match = _brandByLower[name.toLowerCase()];
      if (match != null && seen.add(match.brandDisplay)) {
        items.add(match);
      }
    }
    if (items.isEmpty && _allBrands.isNotEmpty) {
      return _allBrands.take(9).toList();
    }
    return items;
  }

  Future<void> _scanFromSource(ImageSource source) async {
    if (source == ImageSource.gallery) {
      await _scanMultipleGalleryPhotos();
      return;
    }

    if (kIsWeb) {
      await _scanCameraOnWeb();
      return;
    }

    try {
      final picked = await _picker.pickImage(source: ImageSource.camera);
      if (picked == null) return;
      await _processPickedPhotos([picked]);
    } on PlatformException catch (e) {
      _showMessage('Camera/permission error: ${e.message ?? e.code}');
    }
  }

  Future<void> _scanMultipleGalleryPhotos() async {
    try {
      final pickedList = await _picker.pickMultiImage();
      if (pickedList.isEmpty) return;
      await _processPickedPhotos(pickedList);
    } on PlatformException catch (e) {
      _showMessage('Photo picker permission error: ${e.message ?? e.code}');
    } catch (e) {
      _showMessage('Could not load selected photos: $e');
    }
  }

  Future<void> _processPickedPhotos(List<XFile> pickedList) async {
    setState(() {
      _busy = true;
      _busyMessage = pickedList.length == 1
          ? (kIsWeb
              ? 'Pre-processing & reading strip photo in browser...'
              : 'Reading medicine label on-device...')
          : AppStrings.tf(
              widget.lang,
              'scanning_photos_progress',
              {'current': 1, 'total': pickedList.length},
            );
    });

    try {
      final configRaw =
          await rootBundle.loadString('assets/matcher_config.json');
      final config = MatcherConfig.fromJson(configRaw);
      final brands = _allBrands.isNotEmpty
          ? _allBrands
          : await widget.dbService.loadBrands();

      final scannedPhotos = await scanPickedPhotos(
        files: pickedList,
        brands: brands,
        config: config,
        onProgress: (msg) {
          if (mounted) setState(() => _busyMessage = msg);
        },
      );

      if (!mounted) return;

      // Single photo with <= 1 detected medicine keeps the focused confirm flow.
      if (scannedPhotos.length == 1) {
        final single = scannedPhotos.first;
        if (single.error != null) {
          _showMessage('OCR error: ${single.error}');
          return;
        }
        if (single.rawText.isEmpty) {
          _showMessage(
            'No readable text detected in the image. Try a sharper photo or type the brand name.',
          );
          return;
        }
        if (single.matches.length <= 1) {
          _queryController.text =
              single.rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
          final result = single.matches.isNotEmpty
              ? single.matches.first
              : matchOcrText(single.rawText, brands, config);
          await _openConfirmScreen(single.rawText, result);
          return;
        }
      }

      // Multiple photos OR multiple distinct medicines found in a single photo.
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MultiPhotoResultsScreen(
            initialPhotos: scannedPhotos,
            brands: brands,
            lang: widget.lang,
            onLangChanged: widget.onLangChanged,
            dbService: widget.dbService,
            explainClient: widget.explainClient,
            myMedicineList: widget.myMedicineList,
            ttsService: widget.ttsService,
          ),
        ),
      );
      final saved = await widget.myMedicineList.load();
      if (mounted) setState(() => _savedCount = saved.length);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyMessage = null;
        });
      }
    }
  }

  Future<void> _scanCameraOnWeb() async {
    try {
      setState(() {
        _busy = true;
        _busyMessage = 'Opening on-device camera scanner...';
      });
      final camRes = await scanCameraInBrowser();
      if (camRes.cancelled) return;
      if (camRes.error != null) {
        _showMessage('OCR error: ${camRes.error}');
        return;
      }
      final rawText = camRes.text.trim();
      if (rawText.isEmpty) {
        _showMessage(
          'No readable text detected in the image. Try a sharper photo or type the brand name.',
        );
        return;
      }
      _queryController.text = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
      await _runMatch(rawText, isOcr: true);
    } catch (e) {
      _showMessage('Browser OCR failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyMessage = null;
        });
      }
    }
  }

  Future<void> _openConfirmScreen(String query, MatchResult result) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConfirmMedicineScreen(
          query: query,
          result: result,
          lang: widget.lang,
          onLangChanged: widget.onLangChanged,
          dbService: widget.dbService,
          explainClient: widget.explainClient,
          myMedicineList: widget.myMedicineList,
          ttsService: widget.ttsService,
        ),
      ),
    );
    final saved = await widget.myMedicineList.load();
    if (mounted) setState(() => _savedCount = saved.length);
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _runMatch(String query, {bool isOcr = false}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _busy = true;
      _busyMessage = 'Matching against 1,500 medicine brands...';
    });
    try {
      final configRaw =
          await rootBundle.loadString('assets/matcher_config.json');
      final config = MatcherConfig.fromJson(configRaw);
      final brands = _allBrands.isNotEmpty
          ? _allBrands
          : await widget.dbService.loadBrands();
      final looksMultiLineOcr = isOcr ||
          trimmed.contains('\n') ||
          trimmed.contains(',') ||
          trimmed.contains(';') ||
          trimmed.split(RegExp(r'\s+')).length > 3;

      if (looksMultiLineOcr) {
        final multiMatches =
            matchAllMedicinesInOcrText(trimmed, brands, config);
        if (multiMatches.length >= 2) {
          if (!mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => MultiPhotoResultsScreen(
                initialPhotos: [
                  ScannedPhotoResult(
                    label: 'Scanned Photo',
                    rawText: trimmed,
                    matches: multiMatches,
                  ),
                ],
                brands: brands,
                lang: widget.lang,
                onLangChanged: widget.onLangChanged,
                dbService: widget.dbService,
                explainClient: widget.explainClient,
                myMedicineList: widget.myMedicineList,
                ttsService: widget.ttsService,
              ),
            ),
          );
          final saved = await widget.myMedicineList.load();
          if (mounted) setState(() => _savedCount = saved.length);
          return;
        }
      }

      var result = looksMultiLineOcr
          ? matchOcrText(trimmed, brands, config)
          : matchQuery(trimmed, brands, config);
      if (result.action == 'not_found') {
        result = matchOcrText(trimmed, brands, config);
      }

      if (!mounted) return;
      await _openConfirmScreen(trimmed, result);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyMessage = null;
        });
      }
    }
  }

  Future<void> _runInteractionDemo() async {
    await widget.myMedicineList.add('med_aspirin');
    final saved = await widget.myMedicineList.load();
    if (mounted) setState(() => _savedCount = saved.length);
    await _runMatch('Warfarin');
  }

  void _openMyMedicines() {
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => MyMedicinesScreen(
          dbService: widget.dbService,
          explainClient: widget.explainClient,
          myMedicineList: widget.myMedicineList,
          ttsService: widget.ttsService,
          lang: widget.lang,
          onLangChanged: widget.onLangChanged,
        ),
      ),
    )
        .then((_) async {
      final saved = await widget.myMedicineList.load();
      if (mounted) setState(() => _savedCount = saved.length);
    });
  }

  void _openDatasetCatalog() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DatasetCatalogScreen(
          dbService: widget.dbService,
          explainClient: widget.explainClient,
          myMedicineList: widget.myMedicineList,
          ttsService: widget.ttsService,
          lang: widget.lang,
          onLangChanged: widget.onLangChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final wide = MediaQuery.of(context).size.width >= 700;
    final featured = _visibleFeaturedBrands();

    return AppPageScaffold(
      title: AppStrings.t(lang, 'app_title'),
      lang: lang,
      dbService: widget.dbService,
      showBack: false,
      actions: [
        LangBadgeToggle(lang: lang, onChanged: widget.onLangChanged),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: AppColors.primarySoft,
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _openMyMedicines,
            icon: const Icon(Icons.medication, size: 20),
            label: Text(
              '${AppStrings.t(lang, 'my_medicines')} ($_savedCount)',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ),
        if (kDebugMode)
          IconButton(
            icon: const Icon(Icons.science_outlined),
            tooltip: AppStrings.t(lang, 'batch_eval'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BatchEvalScreen(dbService: widget.dbService),
                ),
              );
            },
          ),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          // Gradient Hero Banner
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0B5D51), Color(0xFF127C6B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x220B5D51),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeroPill(
                      icon: Icons.verified_outlined,
                      text: AppStrings.tf(
                        lang,
                        'hero_pill_meds',
                        {
                          'n': widget.dbService.medicineCount > 0
                              ? widget.dbService.medicineCount
                              : 300,
                        },
                      ),
                    ),
                    _HeroPill(
                      icon: Icons.compare_arrows,
                      text: AppStrings.tf(
                        lang,
                        'hero_pill_inters',
                        {
                          'n': widget.dbService.interactionCount > 0
                              ? widget.dbService.interactionCount
                              : 60,
                        },
                      ),
                    ),
                    _HeroPill(
                      icon: Icons.lock_outline,
                      text: AppStrings.t(lang, 'hero_pill_private'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  AppStrings.t(lang, 'subtitle'),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppStrings.t(lang, 'hero_desc'),
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.45,
                    color: Color(0xFFE4F4F1),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Scan + Search Workbench Card
          SectionCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Two prominent Visual Scan Cards (Camera + Upload Photo)
                if (wide)
                  Row(
                    children: [
                      Expanded(
                        child: _ScanActionTile(
                          icon: Icons.camera_alt_rounded,
                          title: AppStrings.t(lang, 'scan_camera_title'),
                          subtitle: AppStrings.t(lang, 'scan_camera_sub'),
                          accentColor: AppColors.primary,
                          badgeBg: AppColors.primarySoft,
                          onTap: _busy
                              ? null
                              : () => _scanFromSource(ImageSource.camera),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ScanActionTile(
                          icon: Icons.add_photo_alternate_rounded,
                          title: AppStrings.t(lang, 'scan_gallery_title'),
                          subtitle: AppStrings.t(lang, 'scan_gallery_sub'),
                          accentColor: AppColors.secondary,
                          badgeBg: AppColors.secondarySoft,
                          onTap: _busy
                              ? null
                              : () => _scanFromSource(ImageSource.gallery),
                        ),
                      ),
                    ],
                  )
                else ...[
                  _ScanActionTile(
                    icon: Icons.camera_alt_rounded,
                    title: AppStrings.t(lang, 'scan_camera_title'),
                    subtitle: AppStrings.t(lang, 'scan_camera_sub'),
                    accentColor: AppColors.primary,
                    badgeBg: AppColors.primarySoft,
                    onTap: _busy
                        ? null
                        : () => _scanFromSource(ImageSource.camera),
                  ),
                  const SizedBox(height: 10),
                  _ScanActionTile(
                    icon: Icons.add_photo_alternate_rounded,
                    title: AppStrings.t(lang, 'scan_gallery_title'),
                    subtitle: AppStrings.t(lang, 'scan_gallery_sub'),
                    accentColor: AppColors.secondary,
                    badgeBg: AppColors.secondarySoft,
                    onTap: _busy
                        ? null
                        : () => _scanFromSource(ImageSource.gallery),
                  ),
                ],

                if (_busy && _busyMessage != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _busyMessage!,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(
                          color: AppColors.primary,
                          backgroundColor: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(child: Divider(color: AppColors.border)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        AppStrings.t(lang, 'or_search'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider(color: AppColors.border)),
                  ],
                ),
                const SizedBox(height: 16),

                // Typeahead brand search across 1,500 brands
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: RawAutocomplete<BrandRow>(
                        textEditingController: _queryController,
                        focusNode: _searchFocus,
                        displayStringForOption: (b) => b.brandDisplay,
                        optionsBuilder: (TextEditingValue value) {
                          final q = value.text.trim().toLowerCase();
                          if (q.length < 2) {
                            return const Iterable<BrandRow>.empty();
                          }
                          return _allBrands
                              .where((b) =>
                                  b.brandDisplay.toLowerCase().contains(q))
                              .take(8);
                        },
                        onSelected: (BrandRow selected) {
                          _runMatch(selected.brandDisplay);
                        },
                        fieldViewBuilder: (
                          context,
                          controller,
                          focusNode,
                          onFieldSubmitted,
                        ) {
                          return TextField(
                            controller: controller,
                            focusNode: focusNode,
                            onSubmitted: _busy ? null : (v) => _runMatch(v),
                            style: const TextStyle(fontSize: 18),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppColors.canvas,
                              prefixIcon: const Icon(
                                Icons.search,
                                color: AppColors.primary,
                              ),
                              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                                valueListenable: controller,
                                builder: (_, val, __) => val.text.isEmpty
                                    ? const SizedBox.shrink()
                                    : IconButton(
                                        icon: const Icon(Icons.close),
                                        onPressed: () => controller.clear(),
                                      ),
                              ),
                              hintText: AppStrings.t(lang, 'search_hint'),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide:
                                    const BorderSide(color: AppColors.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide:
                                    const BorderSide(color: AppColors.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: AppColors.primary,
                                  width: 2,
                                ),
                              ),
                            ),
                          );
                        },
                        optionsViewBuilder: (context, onSelected, options) {
                          return Align(
                            alignment: Alignment.topLeft,
                            child: Material(
                              elevation: 8,
                              borderRadius: BorderRadius.circular(14),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 280,
                                  maxWidth: 620,
                                ),
                                child: ListView.separated(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 6),
                                  shrinkWrap: true,
                                  itemCount: options.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, index) {
                                    final opt = options.elementAt(index);
                                    return ListTile(
                                      leading: const Icon(
                                        Icons.medication_liquid,
                                        color: AppColors.primary,
                                      ),
                                      title: Text(
                                        opt.brandDisplay,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        opt.medicineId
                                            .replaceFirst('med_', '')
                                            .toUpperCase(),
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                      onTap: () => onSelected(opt),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runMatch(_queryController.text),
                        icon: const Icon(Icons.arrow_forward),
                        label: Text(AppStrings.t(lang, 'find_medicine')),
                      ),
                    ],
                  ],
                ),
                if (!wide) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed:
                        _busy ? null : () => _runMatch(_queryController.text),
                    icon: const Icon(Icons.search),
                    label: Text(AppStrings.t(lang, 'find_medicine')),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(
                        Icons.document_scanner_outlined,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      backgroundColor: AppColors.canvas,
                      side: const BorderSide(color: AppColors.border),
                      label: Text(AppStrings.t(lang, 'try_sample_ocr')),
                      onPressed: _busy
                          ? null
                          : () {
                              const sampleOcr =
                                  'Rx DOLO 500 TABLET IP MICRO LABS LTD MRP Rs 30';
                              _queryController.text = sampleOcr;
                              _runMatch(sampleOcr, isOcr: true);
                            },
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: AppColors.danger,
                      ),
                      backgroundColor: AppColors.dangerSoft,
                      side: const BorderSide(color: Color(0xFFE7A9A6)),
                      label: Text(
                        AppStrings.t(lang, 'check_multiple'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: _busy ? null : _openMyMedicines,
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.bolt,
                        size: 18,
                        color: AppColors.warning,
                      ),
                      backgroundColor: AppColors.warningSoft,
                      side: const BorderSide(color: Color(0xFFE7C785)),
                      label: Text(AppStrings.t(lang, 'instant_demo_inter')),
                      onPressed: _busy ? null : _runInteractionDemo,
                    ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.table_rows_outlined,
                        size: 18,
                        color: AppColors.secondary,
                      ),
                      backgroundColor: AppColors.secondarySoft,
                      side: const BorderSide(color: Color(0xFFC0D4EA)),
                      label: Text(
                        AppStrings.t(lang, 'browse_dataset'),
                        style: const TextStyle(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: _busy ? null : _openDatasetCatalog,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Popular Medicines Browser with Category Pills
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppStrings.t(lang, 'quick_examples'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _openDatasetCatalog,
                      icon: const Icon(Icons.list_alt, size: 18),
                      label: Text(AppStrings.t(lang, 'see_all_300')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final cat in _categories.keys)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              AppStrings.t(lang, _categoryKeyMap[cat] ?? 'cat_all'),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: _selectedCategory == cat
                                    ? Colors.white
                                    : AppColors.ink,
                              ),
                            ),
                            selected: _selectedCategory == cat,
                            selectedColor: AppColors.primary,
                            backgroundColor: AppColors.canvas,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = cat),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 700
                        ? 3
                        : constraints.maxWidth >= 460
                            ? 2
                            : 1;
                    final itemWidth =
                        (constraints.maxWidth - (cols - 1) * 10) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final b in featured)
                          SizedBox(
                            width: itemWidth,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _busy
                                  ? null
                                  : () {
                                      _queryController.text = b.brandDisplay;
                                      _runMatch(b.brandDisplay);
                                    },
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.canvas,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: AppColors.primarySoft,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.medication_outlined,
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            b.brandDisplay,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _subtitleFor(b),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: AppColors.muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _subtitleFor(BrandRow b) {
    final m = _featuredMeta[b.medicineId];
    if (m == null) {
      return b.medicineId.replaceFirst('med_', '').toUpperCase();
    }
    final mol = (m['molecule'] ?? '').toString().toUpperCase();
    final str = (m['strength'] ?? '').toString();
    return (str.isNotEmpty && str != 'NA') ? '$mol • $str' : mol;
  }
}

class _HeroPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HeroPill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final Color badgeBg;
  final VoidCallback? onTap;

  const _ScanActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.badgeBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accentColor, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios, size: 16, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }
}
