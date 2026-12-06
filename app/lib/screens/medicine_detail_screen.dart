import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/my_medicine_list.dart';
import '../core/speech_formatter.dart';
import '../core/tts_service.dart';
import '../widgets/app_shell.dart';
import 'my_medicines_screen.dart';

class MedicineDetailScreen extends StatefulWidget {
  final String medicineId;
  final String brandDisplay;
  final String lang;
  final ValueChanged<String>? onLangChanged;
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;

  const MedicineDetailScreen({
    super.key,
    required this.medicineId,
    required this.brandDisplay,
    required this.lang,
    this.onLangChanged,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
  });

  @override
  State<MedicineDetailScreen> createState() => _MedicineDetailScreenState();
}

class _MedicineDetailScreenState extends State<MedicineDetailScreen> {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _medInfo;
  List<Map<String, dynamic>> _interactions = [];
  List<String> _savedIds = [];
  String? _error;
  double _speechRate = 0.5;
  bool _isSaved = false;
  bool _isSpeaking = false;
  String _voiceName = '';
  late String _lang;

  @override
  void initState() {
    super.initState();
    _lang = widget.lang;
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        widget.explainClient.explain(widget.medicineId, _lang),
        widget.dbService.getMedicineInfo(widget.medicineId),
        widget.myMedicineList.load(),
        widget.ttsService.activeVoiceLabel(_lang),
      ]);
      final explainData = results[0] as Map<String, dynamic>;
      final medInfo = results[1] as Map<String, dynamic>?;
      final savedIds = results[2] as List<String>;
      final voiceLabel = results[3] as String;

      final checkIds = {...savedIds, widget.medicineId}.toList();
      final allInteractions = await widget.dbService.findInteractions(checkIds);
      final currentMol =
          (medInfo?['molecule'] as String? ?? '').trim().toLowerCase();
      final relevantInteractions = allInteractions
          .where(
            (i) =>
                i['molecule_a'] == currentMol || i['molecule_b'] == currentMol,
          )
          .toList();

      if (!mounted) return;
      setState(() {
        _data = explainData;
        _medInfo = medInfo;
        _savedIds = savedIds;
        _isSaved = savedIds.contains(widget.medicineId);
        _interactions = relevantInteractions;
        _voiceName = voiceLabel;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  String _interactionText(Map<String, dynamic> inter) {
    final raw = inter['advice_json'];
    final map = raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    return ((map[_lang] ?? map['en']) as Map<String, dynamic>)['text']
        .toString();
  }

  String _buildFullSpeechScript() {
    final alerts = [
      for (final inter in _interactions)
        '${inter["severity"]} interaction between ${inter["molecule_a"]} and ${inter["molecule_b"]}. ${_interactionText(inter)}',
    ];
    final sections =
        (_data?['sections'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    return buildHumanizedMedicineScript(
      lang: _lang,
      brandDisplay: widget.brandDisplay,
      medInfo: _medInfo,
      interactionAlerts: alerts,
      sections: sections,
    );
  }

  Future<void> _speakText(String script) async {
    setState(() => _isSpeaking = true);
    await widget.ttsService.speak(script, _lang, rate: _speechRate);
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
                AppStrings.tf(_lang, 'source_ids_label', {'ids': sourceIds.join(", ")}),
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

  @override
  void dispose() {
    widget.ttsService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang;
    final sections =
        (_data?['sections'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final sourceIds = ((_data?['source_ids'] as List<dynamic>?) ?? [])
        .map((e) => e.toString())
        .toList();

    return AppPageScaffold(
      title: widget.brandDisplay,
      lang: lang,
      dbService: widget.dbService,
      actions: [
        LangBadgeToggle(
          lang: lang,
          onChanged: (newLang) {
            if (newLang == _lang) return;
            widget.ttsService.stop();
            setState(() {
              _lang = newLang;
              _data = null;
            });
            widget.onLangChanged?.call(newLang);
            _load();
          },
        ),
        if (sourceIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
              ),
              onPressed: () => _showSources(sourceIds),
              icon: const Icon(Icons.menu_book_outlined, size: 19),
              label: Text(AppStrings.t(lang, 'sources')),
            ),
          ),
      ],
      child: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, style: const TextStyle(fontSize: 18)),
              ),
            )
          : _data == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    // Hero Composition Card
                    SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppStrings.t(lang, 'composition_title'),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primary,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.brandDisplay,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.secondarySoft,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  AppStrings.tf(
                                    lang,
                                    'mode_label',
                                    {'mode': _data!["mode"].toString().toUpperCase()},
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_medInfo != null) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _MetaPill(
                                  label: AppStrings.t(lang, 'molecule_label'),
                                  value: _medInfo!['molecule']
                                      .toString()
                                      .toUpperCase(),
                                ),
                                if ((_medInfo!['strength'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  _MetaPill(
                                    label: AppStrings.t(lang, 'strength_label'),
                                    value: _medInfo!['strength'].toString(),
                                  ),
                                if ((_medInfo!['form'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  _MetaPill(
                                    label: AppStrings.t(lang, 'form_label'),
                                    value: _medInfo!['form']
                                        .toString()
                                        .toUpperCase(),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isSaved
                                    ? null
                                    : () async {
                                        await widget.myMedicineList
                                            .add(widget.medicineId);
                                        if (!context.mounted) return;
                                        setState(() => _isSaved = true);
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              AppStrings.t(
                                                lang,
                                                'saved_snackbar',
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                icon: Icon(
                                  _isSaved
                                      ? Icons.check_circle
                                      : Icons.bookmark_add_outlined,
                                ),
                                label: Text(
                                  _isSaved
                                      ? AppStrings.t(lang, 'saved_in_list')
                                      : AppStrings.t(lang, 'save_to_list'),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => MyMedicinesScreen(
                                        dbService: widget.dbService,
                                        explainClient: widget.explainClient,
                                        myMedicineList: widget.myMedicineList,
                                        ttsService: widget.ttsService,
                                        lang: lang,
                                        onLangChanged: (newLang) {
                                          setState(() {
                                            _lang = newLang;
                                            _data = null;
                                          });
                                          widget.onLangChanged?.call(newLang);
                                          _load();
                                        },
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.medication_outlined),
                                label: Text(
                                  '${AppStrings.t(lang, 'my_medicines')} (${_savedIds.length + (_isSaved && !_savedIds.contains(widget.medicineId) ? 1 : 0)})',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Interaction Check Banner
                    SectionCard(
                      backgroundColor: _interactions.isNotEmpty
                          ? AppColors.dangerSoft
                          : AppColors.successSoft,
                      borderColor: _interactions.isNotEmpty
                          ? const Color(0xFFE7A9A6)
                          : const Color(0xFFB3DBC0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _interactions.isNotEmpty
                                    ? Icons.warning_amber_rounded
                                    : Icons.verified_user_outlined,
                                color: _interactions.isNotEmpty
                                    ? AppColors.danger
                                    : AppColors.success,
                                size: 26,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  AppStrings.t(lang, 'interaction_title'),
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_interactions.isNotEmpty)
                            for (final inter in _interactions)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.danger,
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
                                      _interactionText(inter),
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                          else
                            Text(
                              _savedIds.isEmpty
                                  ? AppStrings.t(lang, 'no_saved_yet')
                                  : AppStrings.t(lang, 'no_interactions_saved'),
                              style: const TextStyle(fontSize: 17),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Voice Guidance Player Card
                    SectionCard(
                      backgroundColor: AppColors.primarySoft,
                      borderColor: const Color(0xFFB5DDD4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _speakText(_buildFullSpeechScript()),
                                  icon: Icon(
                                    _isSpeaking
                                        ? Icons.graphic_eq
                                        : Icons.volume_up,
                                  ),
                                  label: Text(
                                    _isSpeaking
                                        ? AppStrings.t(lang, 'speaking_now')
                                        : AppStrings.t(lang, 'speak_replay'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: AppColors.surface,
                                ),
                                onPressed: _stopSpeech,
                                icon: const Icon(Icons.stop_circle_outlined),
                                label:
                                    Text(AppStrings.t(lang, 'stop_speaking')),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${AppStrings.t(lang, 'speech_rate')}:',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              ChoiceChip(
                                label: Text(AppStrings.t(lang, 'slow')),
                                selected: _speechRate == 0.35,
                                onSelected: (_) =>
                                    setState(() => _speechRate = 0.35),
                              ),
                              ChoiceChip(
                                label: Text(AppStrings.t(lang, 'normal')),
                                selected: _speechRate == 0.5,
                                onSelected: (_) =>
                                    setState(() => _speechRate = 0.5),
                              ),
                              ChoiceChip(
                                label: Text(AppStrings.t(lang, 'fast')),
                                selected: _speechRate == 0.7,
                                onSelected: (_) =>
                                    setState(() => _speechRate = 0.7),
                              ),
                              if (_voiceName.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Text(
                                    AppStrings.tf(
                                      lang,
                                      'voice_label',
                                      {'name': _voiceName},
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 4 Curated Sections in responsive 2x2 grid or stack
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCol = constraints.maxWidth >= 680;
                        final specs = [
                          (
                            'purpose',
                            Icons.medical_information_outlined,
                            AppColors.primary,
                            AppColors.primarySoft
                          ),
                          (
                            'timing',
                            Icons.schedule_outlined,
                            AppColors.secondary,
                            AppColors.secondarySoft
                          ),
                          (
                            'precautions',
                            Icons.shield_outlined,
                            AppColors.warning,
                            AppColors.warningSoft
                          ),
                          (
                            'warning_signs',
                            Icons.report_problem_outlined,
                            AppColors.danger,
                            AppColors.dangerSoft
                          ),
                        ];
                        final cardWidth = twoCol
                            ? (constraints.maxWidth - 14) / 2
                            : constraints.maxWidth;
                        return Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            for (final s in specs)
                              if (sections.containsKey(s.$1))
                                SizedBox(
                                  width: cardWidth,
                                  child: _GuidanceSectionCard(
                                    lang: lang,
                                    title: AppStrings.t(lang, s.$1),
                                    icon: s.$2,
                                    accentColor: s.$3,
                                    badgeBg: s.$4,
                                    items: (sections[s.$1] as List<dynamic>),
                                    onTapSource: _showSources,
                                    onListen: () {
                                      final txt = (sections[s.$1] as List<dynamic>)
                                          .map((e) => humanizeForSpeech(
                                                (e as Map<String, dynamic>)['text']
                                                    .toString(),
                                                lang: lang,
                                              ))
                                          .join(' ');
                                      _speakText(
                                          '${AppStrings.t(lang, s.$1)}. $txt');
                                    },
                                  ),
                                ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  final String label;
  final String value;

  const _MetaPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 15, color: AppColors.ink),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(color: AppColors.muted),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuidanceSectionCard extends StatelessWidget {
  final String lang;
  final String title;
  final IconData icon;
  final Color accentColor;
  final Color badgeBg;
  final List<dynamic> items;
  final Future<void> Function(List<String>) onTapSource;
  final VoidCallback onListen;

  const _GuidanceSectionCard({
    required this.lang,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.badgeBg,
    required this.items,
    required this.onTapSource,
    required this.onListen,
  });

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                icon: Icon(Icons.volume_up_outlined, color: accentColor),
                tooltip: 'Listen to $title',
                onPressed: onListen,
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final item in items) ...[
            Text(
              (item as Map<String, dynamic>)['text'].toString(),
              style: const TextStyle(fontSize: 18, height: 1.45),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => onTapSource([item['source_id'].toString()]),
              child: Text(
                AppStrings.tf(
                  lang,
                  'source_label',
                  {'id': item["source_id"].toString()},
                ),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: accentColor,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
