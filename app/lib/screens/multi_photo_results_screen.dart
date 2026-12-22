import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/interaction_checker.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import '../core/photo_scanner.dart';
import '../core/speech_formatter.dart';
import '../core/tts_service.dart';
import '../widgets/app_shell.dart';
import 'medicine_detail_screen.dart';

class _DetectedMedicineEntry {
  final MatchResult sourceResult;
  MatchCandidate selected;
  final List<String> photoLabels;
  bool confirmed;
  Map<String, dynamic>? medInfo;
  Map<String, dynamic>? explainData;
  String? loadError;

  _DetectedMedicineEntry({
    required this.sourceResult,
    required this.selected,
    required this.photoLabels,
    this.confirmed = false,
  });

  List<MatchCandidate> get alternatives => sourceResult.candidates
      .where((c) => c.medicineId != selected.medicineId)
      .toList();
}

/// Displays all distinct medicines detected across one or more uploaded photos,
/// with cross-medicine interaction screening, inline verified guidance (R1–R3),
/// voice readout, and explicit user confirmation (R6: no auto-accept).
class MultiPhotoResultsScreen extends StatefulWidget {
  final List<ScannedPhotoResult> initialPhotos;
  final List<BrandRow> brands;
  final String lang;
  final ValueChanged<String>? onLangChanged;
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;

  const MultiPhotoResultsScreen({
    super.key,
    required this.initialPhotos,
    required this.brands,
    required this.lang,
    this.onLangChanged,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
  });

  @override
  State<MultiPhotoResultsScreen> createState() =>
      _MultiPhotoResultsScreenState();
}

class _MultiPhotoResultsScreenState extends State<MultiPhotoResultsScreen> {
  final ImagePicker _picker = ImagePicker();
  final List<ScannedPhotoResult> _photos = [];
  final List<_DetectedMedicineEntry> _entries = [];

  late String _lang;
  RegimenCheckReport? _regimenReport;
  bool _loadingDetails = true;
  bool _busyAdding = false;
  String? _busyMessage;
  bool _isSpeaking = false;
  bool _savingConfirmed = false;
  Set<String> _savedIds = {};

  @override
  void initState() {
    super.initState();
    _lang = widget.lang;
    _photos.addAll(widget.initialPhotos);
    _rebuildEntriesFromPhotos(widget.initialPhotos);
    _loadAllMedicineData();
  }

  @override
  void dispose() {
    widget.ttsService.stop();
    super.dispose();
  }

  void _rebuildEntriesFromPhotos(List<ScannedPhotoResult> addedPhotos) {
    final indexByMedId = <String, int>{
      for (var i = 0; i < _entries.length; i++) _entries[i].selected.medicineId: i,
    };

    for (final photo in addedPhotos) {
      for (final match in photo.matches) {
        if (match.candidates.isEmpty) continue;
        final top = match.candidates.first;
        final existingIdx = indexByMedId[top.medicineId];
        if (existingIdx != null) {
          final existing = _entries[existingIdx];
          if (!existing.photoLabels.contains(photo.label)) {
            existing.photoLabels.add(photo.label);
          }
          if (top.score > existing.selected.score) {
            existing.selected = top;
          }
        } else {
          indexByMedId[top.medicineId] = _entries.length;
          _entries.add(
            _DetectedMedicineEntry(
              sourceResult: match,
              selected: top,
              photoLabels: [photo.label],
            ),
          );
        }
      }
    }
  }

  Future<void> _loadAllMedicineData() async {
    setState(() => _loadingDetails = true);
    try {
      final saved = await widget.myMedicineList.load();
      await Future.wait([
        for (final entry in _entries) _loadEntryData(entry),
      ]);
      final medIds = _entries.map((e) => e.selected.medicineId).toList();
      final report = await analyzeMedicineRegimen(widget.dbService, medIds);
      if (!mounted) return;
      setState(() {
        _savedIds = saved.toSet();
        _regimenReport = report;
        _loadingDetails = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loadingDetails = false);
      }
    }
  }

  Future<void> _loadEntryData(_DetectedMedicineEntry entry) async {
    try {
      final res = await Future.wait([
        widget.explainClient.explain(entry.selected.medicineId, _lang),
        widget.dbService.getMedicineInfo(entry.selected.medicineId),
      ]);
      entry.explainData = res[0];
      entry.medInfo = res[1];
      entry.loadError = null;
    } catch (e) {
      entry.loadError = e.toString();
    }
  }

  Future<void> _refreshRegimen() async {
    final medIds = _entries.map((e) => e.selected.medicineId).toList();
    final report = await analyzeMedicineRegimen(widget.dbService, medIds);
    if (mounted) {
      setState(() => _regimenReport = report);
    }
  }

  Future<void> _addMorePhotos() async {
    try {
      final picked = await _picker.pickMultiImage();
      if (picked.isEmpty) return;
      if (!mounted) return;
      setState(() {
        _busyAdding = true;
        _busyMessage = AppStrings.tf(
          _lang,
          'scanning_photos_progress',
          {'current': 1, 'total': picked.length},
        );
      });

      final configRaw =
          await rootBundle.loadString('assets/matcher_config.json');
      final config = MatcherConfig.fromJson(configRaw);
      final brands = widget.brands.isNotEmpty
          ? widget.brands
          : await widget.dbService.loadBrands();

      final scanned = await scanPickedPhotos(
        files: picked,
        brands: brands,
        config: config,
        startIndex: _photos.length + 1,
        onProgress: (msg) {
          if (mounted) setState(() => _busyMessage = msg);
        },
      );

      if (!mounted) return;
      setState(() {
        _photos.addAll(scanned);
        _rebuildEntriesFromPhotos(scanned);
      });
      await _loadAllMedicineData();
    } on PlatformException catch (e) {
      _showSnack('Permission/picker error: ${e.message ?? e.code}');
    } catch (e) {
      _showSnack('Could not scan added photos: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busyAdding = false;
          _busyMessage = null;
        });
      }
    }
  }

  Future<void> _selectAlternative(
    _DetectedMedicineEntry entry,
    MatchCandidate alt,
  ) async {
    final duplicateIdx = _entries.indexWhere(
      (e) => e != entry && e.selected.medicineId == alt.medicineId,
    );
    if (duplicateIdx != -1) {
      final existing = _entries[duplicateIdx];
      for (final lbl in entry.photoLabels) {
        if (!existing.photoLabels.contains(lbl)) {
          existing.photoLabels.add(lbl);
        }
      }
      existing.confirmed = true;
      setState(() => _entries.remove(entry));
      await _refreshRegimen();
      return;
    }

    setState(() {
      entry.selected = alt;
      entry.confirmed = true; // User explicitly chose this match (R6).
      entry.explainData = null;
      entry.medInfo = null;
    });
    await _loadEntryData(entry);
    await _refreshRegimen();
    if (mounted) setState(() {});
  }

  Future<void> _removeEntry(_DetectedMedicineEntry entry) async {
    setState(() => _entries.remove(entry));
    await _refreshRegimen();
  }

  void _confirmAll() {
    setState(() {
      for (final e in _entries) {
        e.confirmed = true;
      }
    });
  }

  Future<void> _saveConfirmed() async {
    final confirmed = _entries.where((e) => e.confirmed).toList();
    if (confirmed.isEmpty) return;
    setState(() => _savingConfirmed = true);
    try {
      for (final e in confirmed) {
        await widget.myMedicineList.add(e.selected.medicineId);
        _savedIds.add(e.selected.medicineId);
      }
      _showSnack(
        AppStrings.tf(
          _lang,
          'saved_confirmed_snackbar',
          {'n': confirmed.length},
        ),
      );
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _savingConfirmed = false);
    }
  }

  String _adviceFor(Map<String, dynamic> inter) {
    final raw = inter['advice_json'];
    final map = raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    return ((map[_lang] ?? map['en']) as Map<String, dynamic>)['text']
        .toString();
  }

  String _sourcesFor(Map<String, dynamic> inter) {
    final raw = inter['advice_json'];
    final map = raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    final sids =
        (((map[_lang] ?? map['en']) as Map<String, dynamic>)['source_ids']
                as List<dynamic>?) ??
            [];
    return sids.join(', ');
  }

  Future<void> _speakSingle(_DetectedMedicineEntry entry) async {
    final sections =
        (entry.explainData?['sections'] as Map<String, dynamic>?) ??
            <String, dynamic>{};
    final script = buildHumanizedMedicineScript(
      lang: _lang,
      brandDisplay: entry.selected.matchedBrand,
      medInfo: entry.medInfo,
      interactionAlerts: const [],
      sections: sections,
    );
    setState(() => _isSpeaking = true);
    await widget.ttsService.speak(script, _lang);
    if (mounted) setState(() => _isSpeaking = false);
  }

  Future<void> _speakAll() async {
    if (_entries.isEmpty) return;
    final parts = <String>[];
    final interactions = _regimenReport?.interactions ?? const [];
    final duplicates = _regimenReport?.duplicates ?? const [];

    for (final d in duplicates) {
      parts.add(
        'Duplicate active ingredient ${d.molecule} detected across ${d.medicineIds.length} medicines.',
      );
    }
    for (final i in interactions) {
      parts.add(
        '${i["severity"]} interaction between ${i["molecule_a"]} and ${i["molecule_b"]}. ${humanizeForSpeech(_adviceFor(i), lang: _lang)}',
      );
    }
    for (final entry in _entries) {
      final sections =
          (entry.explainData?['sections'] as Map<String, dynamic>?) ??
              <String, dynamic>{};
      parts.add(
        buildHumanizedMedicineScript(
          lang: _lang,
          brandDisplay: entry.selected.matchedBrand,
          medInfo: entry.medInfo,
          interactionAlerts: const [],
          sections: sections,
        ),
      );
    }

    setState(() => _isSpeaking = true);
    await widget.ttsService.speak(parts.join(' '), _lang);
    if (mounted) setState(() => _isSpeaking = false);
  }

  Future<void> _stopSpeech() async {
    await widget.ttsService.stop();
    if (mounted) setState(() => _isSpeaking = false);
  }

  Future<void> _showSources(List<String> sourceIds) async {
    final sources = await widget.dbService.getSources(sourceIds);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.t(_lang, 'sources')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppStrings.tf(
                  _lang,
                  'source_ids_label',
                  {'ids': sourceIds.join(', ')},
                ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              for (final s in sources)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    '${s["id"]}: ${s["title"]} (${s["publisher"]})\n${s["url"]}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppStrings.t(_lang, 'close_btn')),
          ),
        ],
      ),
    );
  }

  Future<void> _showRawOcrDialog(ScannedPhotoResult photo) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${AppStrings.t(_lang, 'ocr_text_title')} (${photo.label})'),
        content: SingleChildScrollView(
          child: SelectableText(
            photo.error != null
                ? photo.error!
                : (photo.rawText.isEmpty
                    ? AppStrings.t(_lang, 'photo_no_text')
                    : photo.rawText),
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppStrings.t(_lang, 'close_btn')),
          ),
        ],
      ),
    );
  }

  void _openFullDetail(_DetectedMedicineEntry entry) {
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (_) => MedicineDetailScreen(
          medicineId: entry.selected.medicineId,
          brandDisplay: entry.selected.matchedBrand,
          lang: _lang,
          onLangChanged: (newLang) {
            if (newLang == _lang) return;
            widget.ttsService.stop();
            setState(() => _lang = newLang);
            widget.onLangChanged?.call(newLang);
            _loadAllMedicineData();
          },
          dbService: widget.dbService,
          explainClient: widget.explainClient,
          myMedicineList: widget.myMedicineList,
          ttsService: widget.ttsService,
        ),
      ),
    )
        .then((_) async {
      final saved = await widget.myMedicineList.load();
      if (mounted) setState(() => _savedIds = saved.toSet());
    });
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang;
    final confirmedCount = _entries.where((e) => e.confirmed).length;
    final allConfirmed =
        _entries.isNotEmpty && confirmedCount == _entries.length;
    final report = _regimenReport;
    final interactions = report?.interactions ?? const <Map<String, dynamic>>[];
    final duplicates = report?.duplicates ?? const <DuplicateIngredientAlert>[];
    final severity = report?.overallSeverity ?? 'insufficient';

    return AppPageScaffold(
      title: AppStrings.t(lang, 'multi_results_title'),
      lang: lang,
      dbService: widget.dbService,
      actions: [
        LangBadgeToggle(
          lang: lang,
          onChanged: (newLang) {
            if (newLang == _lang) return;
            widget.ttsService.stop();
            setState(() => _lang = newLang);
            widget.onLangChanged?.call(newLang);
            _loadAllMedicineData();
          },
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Summary & Action Toolbar
          SectionCard(
            backgroundColor: AppColors.primarySoft,
            borderColor: const Color(0xFFB5DDD4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.tf(lang, 'multi_summary_counts', {
                    'photos': _photos.length,
                    'meds': _entries.length,
                  }),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.primary,
                      ),
                ),
                if (_entries.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.t(lang, 'confirm_each_hint'),
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.ink,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _busyAdding ? null : _addMorePhotos,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(AppStrings.t(lang, 'add_more_photos')),
                    ),
                    if (_entries.isNotEmpty) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.surface,
                        ),
                        onPressed: _isSpeaking ? _stopSpeech : _speakAll,
                        icon: Icon(
                          _isSpeaking
                              ? Icons.stop_circle_outlined
                              : Icons.volume_up_outlined,
                        ),
                        label: Text(
                          _isSpeaking
                              ? AppStrings.t(lang, 'stop_speaking')
                              : AppStrings.t(lang, 'speak_all_meds'),
                        ),
                      ),
                      if (!allConfirmed)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.surface,
                          ),
                          onPressed: _confirmAll,
                          icon: const Icon(Icons.done_all),
                          label: Text(AppStrings.t(lang, 'confirm_all_shown')),
                        ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                        ),
                        onPressed: (confirmedCount == 0 || _savingConfirmed)
                            ? null
                            : _saveConfirmed,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: Text(
                          AppStrings.tf(
                            lang,
                            'save_confirmed_btn',
                            {'n': confirmedCount},
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_busyAdding && _busyMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _busyMessage!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const LinearProgressIndicator(
                    color: AppColors.primary,
                    backgroundColor: Colors.white,
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Uploaded Photos Breakdown Strip
          SectionCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AppStrings.t(lang, 'photos_breakdown_title')} (${_photos.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final photo in _photos)
                      _PhotoSummaryChip(
                        photo: photo,
                        lang: lang,
                        onTapInspect: () => _showRawOcrDialog(photo),
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Cross-Medicine Interaction Screening Banner
          if (_entries.isNotEmpty)
            SectionCard(
              backgroundColor: severity == 'major'
                  ? AppColors.dangerSoft
                  : severity == 'moderate'
                      ? AppColors.warningSoft
                      : severity == 'clear'
                          ? AppColors.successSoft
                          : AppColors.surface,
              borderColor: severity == 'major'
                  ? const Color(0xFFE7A9A6)
                  : severity == 'moderate'
                      ? const Color(0xFFE7C785)
                      : severity == 'clear'
                          ? const Color(0xFFB3DBC0)
                          : AppColors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        severity == 'major'
                            ? Icons.warning_amber_rounded
                            : severity == 'moderate'
                                ? Icons.info_outline
                                : severity == 'clear'
                                    ? Icons.verified_user_outlined
                                    : Icons.science_outlined,
                        color: severity == 'major'
                            ? AppColors.danger
                            : severity == 'moderate'
                                ? AppColors.warning
                                : AppColors.primary,
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${AppStrings.t(lang, 'multi_interaction_heading')} (${interactions.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_entries.length < 2)
                    Text(
                      AppStrings.t(lang, 'multi_interaction_single'),
                      style: const TextStyle(fontSize: 16, color: AppColors.muted),
                    )
                  else if (interactions.isEmpty && duplicates.isEmpty)
                    Text(
                      AppStrings.t(lang, 'multi_interaction_clear'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  for (final dup in duplicates)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE7C785)),
                      ),
                      child: Text(
                        AppStrings.tf(lang, 'dup_ingredient', {
                          'mol': dup.molecule.toUpperCase(),
                          'count': dup.medicineIds.length,
                        }),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  for (final inter in interactions)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: inter['severity'] == 'major'
                              ? const Color(0xFFE08C87)
                              : const Color(0xFFE7C785),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: inter['severity'] == 'major'
                                  ? AppColors.danger
                                  : AppColors.warning,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${inter["severity"].toString().toUpperCase()} • ${inter["molecule_a"].toString().toUpperCase()} + ${inter["molecule_b"].toString().toUpperCase()}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _adviceFor(inter),
                            style: const TextStyle(fontSize: 16, height: 1.4),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'source_ids: ${_sourcesFor(inter)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

          if (_entries.isNotEmpty) const SizedBox(height: 16),

          // Empty State or Medicine Answer Cards
          if (_entries.isEmpty)
            SectionCard(
              backgroundColor: AppColors.warningSoft,
              borderColor: const Color(0xFFE7C785),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.help_outline,
                        color: AppColors.warning,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          AppStrings.t(lang, 'multi_no_matches_title'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppStrings.t(lang, 'multi_no_matches_body'),
                    style: const TextStyle(fontSize: 17),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(AppStrings.t(lang, 'back_to_search')),
                  ),
                ],
              ),
            )
          else if (_loadingDetails)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final entry in _entries) ...[
              _MedicineAnswerCard(
                entry: entry,
                lang: lang,
                isAlreadySaved: _savedIds.contains(entry.selected.medicineId),
                onToggleConfirm: () {
                  setState(() => entry.confirmed = !entry.confirmed);
                },
                onSelectAlternative: (alt) => _selectAlternative(entry, alt),
                onRemove: () => _removeEntry(entry),
                onListen: () => _speakSingle(entry),
                onOpenDetail: () => _openFullDetail(entry),
                onTapSource: _showSources,
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _PhotoSummaryChip extends StatelessWidget {
  final ScannedPhotoResult photo;
  final String lang;
  final VoidCallback onTapInspect;

  const _PhotoSummaryChip({
    required this.photo,
    required this.lang,
    required this.onTapInspect,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = photo.error != null;
    final noText = !hasError && photo.rawText.trim().isEmpty;
    final count = photo.matches.length;

    final Color bgColor;
    final Color borderColor;
    final String statusText;
    final Color statusColor;

    if (hasError) {
      bgColor = AppColors.dangerSoft;
      borderColor = const Color(0xFFE7A9A6);
      statusText = AppStrings.t(lang, 'photo_error');
      statusColor = AppColors.danger;
    } else if (noText) {
      bgColor = AppColors.warningSoft;
      borderColor = const Color(0xFFE7C785);
      statusText = AppStrings.t(lang, 'photo_no_text');
      statusColor = AppColors.warning;
    } else if (count == 0) {
      bgColor = AppColors.warningSoft;
      borderColor = const Color(0xFFE7C785);
      statusText = AppStrings.t(lang, 'photo_no_match');
      statusColor = AppColors.warning;
    } else {
      bgColor = AppColors.successSoft;
      borderColor = const Color(0xFFB3DBC0);
      statusText = AppStrings.tf(lang, 'photo_med_count', {'n': count});
      statusColor = AppColors.success;
    }

    return InkWell(
      onTap: onTapInspect,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 48,
                height: 48,
                child: photo.previewBytes != null &&
                        photo.previewBytes!.isNotEmpty
                    ? Image.memory(
                        photo.previewBytes!,
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        errorBuilder: (_, __, ___) => Container(
                          color: Colors.white,
                          child: const Icon(
                            Icons.image_outlined,
                            color: AppColors.muted,
                          ),
                        ),
                      )
                    : Container(
                        color: Colors.white,
                        child: const Icon(
                          Icons.image_outlined,
                          color: AppColors.muted,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    photo.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.t(lang, 'view_ocr_text'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MedicineAnswerCard extends StatelessWidget {
  final _DetectedMedicineEntry entry;
  final String lang;
  final bool isAlreadySaved;
  final VoidCallback onToggleConfirm;
  final ValueChanged<MatchCandidate> onSelectAlternative;
  final VoidCallback onRemove;
  final VoidCallback onListen;
  final VoidCallback onOpenDetail;
  final Future<void> Function(List<String>) onTapSource;

  const _MedicineAnswerCard({
    required this.entry,
    required this.lang,
    required this.isAlreadySaved,
    required this.onToggleConfirm,
    required this.onSelectAlternative,
    required this.onRemove,
    required this.onListen,
    required this.onOpenDetail,
    required this.onTapSource,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (entry.selected.score * 100).clamp(0, 100).round();
    final mol = entry.medInfo?['molecule']?.toString().toUpperCase() ?? '';
    final strength = entry.medInfo?['strength']?.toString() ?? '';
    final form = entry.medInfo?['form']?.toString().toUpperCase() ?? '';
    final sections =
        (entry.explainData?['sections'] as Map<String, dynamic>?) ??
            <String, dynamic>{};
    final sourceIds = ((entry.explainData?['source_ids'] as List<dynamic>?) ??
            const <dynamic>[])
        .map((e) => e.toString())
        .toList();

    final sectionSpecs = [
      ('purpose', Icons.medical_information_outlined, AppColors.primary),
      ('timing', Icons.schedule_outlined, AppColors.secondary),
      ('precautions', Icons.shield_outlined, AppColors.warning),
      ('warning_signs', Icons.report_problem_outlined, AppColors.danger),
    ];

    return SectionCard(
      borderColor:
          entry.confirmed ? AppColors.primary : const Color(0xFFE7C785),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: entry.confirmed
                                ? AppColors.successSoft
                                : AppColors.warningSoft,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: entry.confirmed
                                  ? const Color(0xFFB3DBC0)
                                  : const Color(0xFFE7C785),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                entry.confirmed
                                    ? Icons.check_circle
                                    : Icons.help_outline,
                                size: 14,
                                color: entry.confirmed
                                    ? AppColors.success
                                    : AppColors.warning,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                AppStrings.t(
                                  lang,
                                  entry.confirmed
                                      ? 'confirmed_badge'
                                      : 'pending_confirm_badge',
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: entry.confirmed
                                      ? AppColors.success
                                      : AppColors.warning,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.canvas,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            AppStrings.tf(lang, 'match_pct', {'pct': pct}),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        if (isAlreadySaved)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.secondarySoft,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              AppStrings.t(lang, 'saved_in_list'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.secondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      entry.selected.matchedBrand,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    if (mol.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          mol,
                          if (strength.isNotEmpty && strength != 'NA') strength,
                          if (form.isNotEmpty) form,
                        ].join(' • '),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      AppStrings.tf(
                        lang,
                        'found_in_photos',
                        {'photos': entry.photoLabels.join(', ')},
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: AppColors.muted),
                tooltip: 'Remove',
                onPressed: onRemove,
              ),
            ],
          ),

          // Alternative match chips when ambiguous / multiple top candidates (R6)
          if (entry.alternatives.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              AppStrings.t(lang, 'choose_alt_match'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final alt in entry.alternatives)
                  ActionChip(
                    backgroundColor: AppColors.canvas,
                    side: const BorderSide(color: AppColors.border),
                    label: Text(
                      '${alt.matchedBrand} (${(alt.score * 100).round()}%)',
                      style: const TextStyle(fontSize: 13),
                    ),
                    onPressed: () => onSelectAlternative(alt),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 14),
          const Divider(color: AppColors.border),
          const SizedBox(height: 10),

          // Curated Guidance Sections (R1, R3)
          if (entry.loadError != null)
            Text(
              entry.loadError!,
              style: const TextStyle(color: AppColors.danger, fontSize: 15),
            )
          else if (sections.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final spec in sectionSpecs)
              if (sections.containsKey(spec.$1))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(spec.$2, color: spec.$3, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.t(lang, spec.$1),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: spec.$3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            for (final item
                                in (sections[spec.$1] as List<dynamic>))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  (item as Map<String, dynamic>)['text']
                                      .toString(),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.4,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

          const SizedBox(height: 8),

          // Card Footer Actions
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      entry.confirmed ? AppColors.success : AppColors.primary,
                ),
                onPressed: onToggleConfirm,
                icon: Icon(
                  entry.confirmed
                      ? Icons.check_circle
                      : Icons.check_circle_outline,
                  size: 18,
                ),
                label: Text(
                  AppStrings.t(
                    lang,
                    entry.confirmed ? 'confirmed_badge' : 'confirm_btn',
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: onListen,
                icon: const Icon(Icons.volume_up_outlined, size: 18),
                label: Text(AppStrings.t(lang, 'listen_this_med')),
              ),
              OutlinedButton.icon(
                onPressed: onOpenDetail,
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(AppStrings.t(lang, 'view_full_details')),
              ),
              if (sourceIds.isNotEmpty)
                TextButton.icon(
                  onPressed: () => onTapSource(sourceIds),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text(AppStrings.t(lang, 'sources')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
