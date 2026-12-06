import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/interaction_checker.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import '../core/speech_formatter.dart';
import '../core/tts_service.dart';
import '../widgets/app_shell.dart';
import 'medicine_detail_screen.dart';

class MyMedicinesScreen extends StatefulWidget {
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;
  final String lang;
  final ValueChanged<String>? onLangChanged;

  const MyMedicinesScreen({
    super.key,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
    required this.lang,
    this.onLangChanged,
  });

  @override
  State<MyMedicinesScreen> createState() => _MyMedicinesScreenState();
}

class _MyMedicinesScreenState extends State<MyMedicinesScreen> {
  final TextEditingController _addController = TextEditingController();
  final FocusNode _addFocus = FocusNode();

  List<BrandRow> _allBrands = [];
  RegimenCheckReport? _report;
  bool _loading = true;
  late String _lang;

  @override
  void initState() {
    super.initState();
    _lang = widget.lang;
    _init();
  }

  @override
  void dispose() {
    _addController.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final brands = await widget.dbService.loadBrands();
    if (mounted) _allBrands = brands;
    await _refresh();
  }

  Future<void> _refresh() async {
    final ids = await widget.myMedicineList.load();
    final report = await analyzeMedicineRegimen(widget.dbService, ids);
    if (mounted) {
      setState(() {
        _report = report;
        _loading = false;
      });
    }
  }

  Future<void> _addFromInput(String rawInput) async {
    final text = rawInput.trim();
    if (text.isEmpty) return;

    final configRaw = await rootBundle.loadString('assets/matcher_config.json');
    final config = MatcherConfig.fromJson(configRaw);
    final brands =
        _allBrands.isNotEmpty ? _allBrands : await widget.dbService.loadBrands();

    final matches = matchMultipleMedicineInputs(text, brands, config);
    if (matches.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No matching medicines found for "$text".')),
        );
      }
      return;
    }

    for (final m in matches) {
      await widget.myMedicineList.add(m.medicineId);
    }
    _addController.clear();
    await _refresh();

    if (mounted) {
      final names = matches.map((m) => m.matchedBrand).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added: $names')),
      );
    }
  }

  Future<void> _loadPresetRegimen(List<String> medicineIds, String label) async {
    final existing = await widget.myMedicineList.load();
    for (final id in existing) {
      await widget.myMedicineList.remove(id);
    }
    for (final id in medicineIds) {
      await widget.myMedicineList.add(id);
    }
    await _refresh();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Loaded preset: $label')),
      );
    }
  }

  Future<void> _clearAll() async {
    final ids = List<String>.from(_report?.medicineIds ?? const <String>[]);
    for (final id in ids) {
      await widget.myMedicineList.remove(id);
    }
    await _refresh();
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

  @override
  Widget build(BuildContext context) {
    final lang = _lang;
    final report = _report;
    final medIds = report?.medicineIds ?? const <String>[];
    final medDetails = report?.medicineDetails ?? const <String, Map<String, dynamic>>{};
    final interactions = report?.interactions ?? const <Map<String, dynamic>>[];
    final duplicates = report?.duplicates ?? const <DuplicateIngredientAlert>[];
    final severity = report?.overallSeverity ?? 'insufficient';

    return AppPageScaffold(
      title: AppStrings.t(lang, 'check_multiple'),
      lang: lang,
      dbService: widget.dbService,
      actions: [
        LangBadgeToggle(
          lang: lang,
          onChanged: (newLang) {
            setState(() => _lang = newLang);
            widget.onLangChanged?.call(newLang);
          },
        ),
      ],
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Add 2-3+ medicines card
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Add Medicines You Take Together',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Type one medicine at a time or enter 2–4 separated by commas (e.g. "Ecosprin 75, Warfarin, Atorva") to check interactions and duplicate ingredients.',
                        style: TextStyle(fontSize: 15, color: AppColors.muted),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: RawAutocomplete<BrandRow>(
                              textEditingController: _addController,
                              focusNode: _addFocus,
                              displayStringForOption: (b) => b.brandDisplay,
                              optionsBuilder: (TextEditingValue value) {
                                final raw = value.text;
                                // Only autocomplete when typing a single medicine (no comma yet).
                                if (raw.contains(',') || raw.contains('+')) {
                                  return const Iterable<BrandRow>.empty();
                                }
                                final q = raw.trim().toLowerCase();
                                if (q.length < 2) {
                                  return const Iterable<BrandRow>.empty();
                                }
                                return _allBrands
                                    .where((b) =>
                                        b.brandDisplay.toLowerCase().contains(q))
                                    .take(7);
                              },
                              onSelected: (BrandRow selected) async {
                                await widget.myMedicineList
                                    .add(selected.medicineId);
                                _addController.clear();
                                await _refresh();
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
                                  onSubmitted: _addFromInput,
                                  style: const TextStyle(fontSize: 17),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.canvas,
                                    prefixIcon: const Icon(
                                      Icons.playlist_add,
                                      color: AppColors.primary,
                                    ),
                                    hintText:
                                        'e.g. Ecosprin 75, Warfarin, Atorva',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              optionsViewBuilder:
                                  (context, onSelected, options) {
                                return Align(
                                  alignment: Alignment.topLeft,
                                  child: Material(
                                    elevation: 8,
                                    borderRadius: BorderRadius.circular(14),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxHeight: 250,
                                        maxWidth: 560,
                                      ),
                                      child: ListView.separated(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        shrinkWrap: true,
                                        itemCount: options.length,
                                        separatorBuilder: (_, __) =>
                                            const Divider(height: 1),
                                        itemBuilder: (context, index) {
                                          final opt = options.elementAt(index);
                                          return ListTile(
                                            leading: const Icon(
                                              Icons.add_circle_outline,
                                              color: AppColors.primary,
                                            ),
                                            title: Text(opt.brandDisplay),
                                            subtitle: Text(
                                              opt.medicineId
                                                  .replaceFirst('med_', '')
                                                  .toUpperCase(),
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
                          const SizedBox(width: 10),
                          ElevatedButton.icon(
                            onPressed: () =>
                                _addFromInput(_addController.text),
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(
                              Icons.warning_amber_rounded,
                              size: 17,
                              color: AppColors.danger,
                            ),
                            backgroundColor: AppColors.dangerSoft,
                            side: const BorderSide(color: Color(0xFFE7A9A6)),
                            label: const Text('2-Drug: Aspirin + Warfarin'),
                            onPressed: () => _loadPresetRegimen(
                              ['med_aspirin', 'med_warfarin'],
                              'Aspirin + Warfarin',
                            ),
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.warning_amber_rounded,
                              size: 17,
                              color: AppColors.danger,
                            ),
                            backgroundColor: AppColors.dangerSoft,
                            side: const BorderSide(color: Color(0xFFE7A9A6)),
                            label: const Text(
                              '3-Drug: Atorvastatin + Fluconazole + Colchicine',
                            ),
                            onPressed: () => _loadPresetRegimen(
                              [
                                'med_atorvastatin',
                                'med_fluconazole',
                                'med_colchicine',
                              ],
                              'Atorvastatin + Fluconazole + Colchicine',
                            ),
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.check_circle_outline,
                              size: 17,
                              color: AppColors.success,
                            ),
                            backgroundColor: AppColors.successSoft,
                            side: const BorderSide(color: Color(0xFFB3DBC0)),
                            label: const Text(
                              '3-Drug Clear: Dolo 500 + PAN 40 + Metformin',
                            ),
                            onPressed: () => _loadPresetRegimen(
                              [
                                'med_paracetamol',
                                'med_pantoprazole',
                                'med_metformin',
                              ],
                              'Paracetamol + Pantoprazole + Metformin',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Screening Result Card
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
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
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
                                size: 28,
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${AppStrings.t(lang, 'interactions_heading')} (${interactions.length})',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  if (medIds.length >= 2)
                                    Text(
                                      '${medIds.length} medicines • ${report?.pairsChecked ?? 0} pairs screened against 60 curated pairs',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          if (interactions.isNotEmpty || duplicates.isNotEmpty)
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: severity == 'major'
                                    ? AppColors.danger
                                    : AppColors.warning,
                              ),
                              onPressed: () {
                                final parts = <String>[];
                                for (final d in duplicates) {
                                  parts.add(
                                    'Duplicate active ingredient ${d.molecule} detected across ${d.medicineIds.length} medicines.',
                                  );
                                }
                                for (final i in interactions) {
                                  parts.add(
                                    '${i["severity"]} interaction between ${i["molecule_a"]} and ${i["molecule_b"]}. ${humanizeForSpeech(_adviceFor(i), lang: lang)}',
                                  );
                                }
                                widget.ttsService.speak(parts.join(' '), lang);
                              },
                              icon: const Icon(Icons.volume_up),
                              label: Text(
                                AppStrings.t(lang, 'speak_interactions'),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (medIds.length < 2)
                        Text(
                          AppStrings.t(lang, 'add_two_prompt'),
                          style: const TextStyle(
                            fontSize: 17,
                            color: AppColors.muted,
                          ),
                        )
                      else if (interactions.isEmpty && duplicates.isEmpty)
                        Text(
                          AppStrings.t(lang, 'no_pair_interactions'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      for (final dup in duplicates)
                        Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE7C785)),
                          ),
                          child: Text(
                            'DUPLICATE INGREDIENT: ${dup.molecule.toUpperCase()} appears in ${dup.medicineIds.length} medicines in your list. Taking multiple brands of the same ingredient may cause double dosing.',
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
                          padding: const EdgeInsets.all(14),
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
                              const SizedBox(height: 8),
                              Text(
                                _adviceFor(inter),
                                style: const TextStyle(
                                  fontSize: 17,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'source_ids: ${_sourcesFor(inter)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Active Regimen List
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${AppStrings.t(lang, 'my_medicines')} (${medIds.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (medIds.isNotEmpty)
                            TextButton.icon(
                              onPressed: _clearAll,
                              icon: const Icon(
                                Icons.delete_sweep_outlined,
                                color: AppColors.danger,
                              ),
                              label: const Text(
                                'Clear All',
                                style: TextStyle(color: AppColors.danger),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppStrings.t(lang, 'saved_on_device'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (medIds.isEmpty)
                        const Text(
                          'No medicines added yet. Type above or tap a preset regimen to test multi-medicine screening.',
                          style: TextStyle(
                            fontSize: 16,
                            color: AppColors.muted,
                          ),
                        )
                      else
                        for (final id in medIds)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: AppColors.canvas,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              leading: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.medication_outlined,
                                  color: AppColors.primary,
                                ),
                              ),
                              title: Text(
                                (medDetails[id]?['molecule']
                                        ?.toString()
                                        .toUpperCase()) ??
                                    id,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                medDetails[id] != null
                                    ? '${medDetails[id]!["strength"]} • ${medDetails[id]!["form"]}'
                                    : id,
                                style: const TextStyle(fontSize: 15),
                              ),
                              onTap: () {
                                final title = medDetails[id]?['molecule']
                                        ?.toString()
                                        .toUpperCase() ??
                                    id;
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => MedicineDetailScreen(
                                      medicineId: id,
                                      brandDisplay: title,
                                      lang: lang,
                                      onLangChanged: (newLang) {
                                        setState(() => _lang = newLang);
                                        widget.onLangChanged?.call(newLang);
                                      },
                                      dbService: widget.dbService,
                                      explainClient: widget.explainClient,
                                      myMedicineList: widget.myMedicineList,
                                      ttsService: widget.ttsService,
                                    ),
                                  ),
                                );
                              },
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.danger,
                                ),
                                tooltip: 'Remove',
                                onPressed: () async {
                                  await widget.myMedicineList.remove(id);
                                  await _refresh();
                                },
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
