import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/my_medicine_list.dart';
import '../core/tts_service.dart';
import '../widgets/app_shell.dart';
import 'medicine_detail_screen.dart';

class DatasetCatalogScreen extends StatefulWidget {
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;
  final String lang;
  final ValueChanged<String>? onLangChanged;

  const DatasetCatalogScreen({
    super.key,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
    required this.lang,
    this.onLangChanged,
  });

  @override
  State<DatasetCatalogScreen> createState() => _DatasetCatalogScreenState();
}

class _DatasetCatalogScreenState extends State<DatasetCatalogScreen> {
  final TextEditingController _filterController = TextEditingController();
  late String _lang;
  int _tabIndex = 0; // 0 = Medicines, 1 = Interactions
  String _severityFilter = 'all'; // all | major | moderate
  String _query = '';
  bool _loading = true;
  List<Map<String, dynamic>> _medicines = [];
  List<Map<String, dynamic>> _interactions = [];

  @override
  void initState() {
    super.initState();
    _lang = widget.lang;
    _load();
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      widget.dbService.getAllMedicinesCatalog(),
      widget.dbService.getAllInteractionsCatalog(),
    ]);
    if (!mounted) return;
    setState(() {
      _medicines = results[0];
      _interactions = results[1];
      _loading = false;
    });
  }

  String _adviceFor(Map<String, dynamic> inter) {
    final raw = inter['advice_json'];
    final map = raw is String
        ? jsonDecode(raw) as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    return ((map[_lang] ?? map['en']) as Map<String, dynamic>)['text']
        .toString();
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang;
    final q = _query.trim().toLowerCase();

    final filteredMeds = q.isEmpty
        ? _medicines
        : _medicines.where((m) {
            final mol = (m['molecule'] ?? '').toString().toLowerCase();
            final form = (m['form'] ?? '').toString().toLowerCase();
            final brands = (m['brands'] as List<dynamic>)
                .map((e) => e.toString().toLowerCase())
                .join(' ');
            return mol.contains(q) || form.contains(q) || brands.contains(q);
          }).toList();

    final filteredInters = _interactions.where((i) {
      if (_severityFilter != 'all' && i['severity'] != _severityFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final a = (i['molecule_a'] ?? '').toString().toLowerCase();
      final b = (i['molecule_b'] ?? '').toString().toLowerCase();
      final adv = _adviceFor(i).toLowerCase();
      return a.contains(q) || b.contains(q) || adv.contains(q);
    }).toList();

    return AppPageScaffold(
      title: AppStrings.t(lang, 'browse_dataset'),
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
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                  child: SectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  label: Text(
                                    AppStrings.tf(lang, 'tab_meds', {'n': _medicines.length}),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _tabIndex == 0
                                          ? Colors.white
                                          : AppColors.ink,
                                    ),
                                  ),
                                  selected: _tabIndex == 0,
                                  selectedColor: AppColors.primary,
                                  onSelected: (_) =>
                                      setState(() => _tabIndex = 0),
                                ),
                                ChoiceChip(
                                  label: Text(
                                    AppStrings.tf(lang, 'tab_inters', {'n': _interactions.length}),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _tabIndex == 1
                                          ? Colors.white
                                          : AppColors.ink,
                                    ),
                                  ),
                                  selected: _tabIndex == 1,
                                  selectedColor: AppColors.primary,
                                  onSelected: (_) =>
                                      setState(() => _tabIndex = 1),
                                ),
                              ],
                            ),
                            if (_tabIndex == 1)
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final sev in ['all', 'major', 'moderate'])
                                    FilterChip(
                                      label: Text(AppStrings.t(lang, 'sev_$sev')),
                                      selected: _severityFilter == sev,
                                      onSelected: (_) =>
                                          setState(() => _severityFilter = sev),
                                    ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _filterController,
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: AppColors.canvas,
                            prefixIcon: const Icon(
                              Icons.filter_list,
                              color: AppColors.primary,
                            ),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      _filterController.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                            hintText: _tabIndex == 0
                                ? AppStrings.t(lang, 'filter_meds_hint')
                                : AppStrings.t(lang, 'filter_inters_hint'),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: AppColors.border),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _tabIndex == 0
                              ? AppStrings.tf(lang, 'showing_meds', {
                                  'shown': filteredMeds.length,
                                  'total': _medicines.length,
                                })
                              : AppStrings.tf(lang, 'showing_inters', {
                                  'shown': filteredInters.length,
                                  'total': _interactions.length,
                                }),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _tabIndex == 0
                      ? ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: filteredMeds.length,
                          itemBuilder: (context, index) {
                            final m = filteredMeds[index];
                            final brands = (m['brands'] as List<dynamic>)
                                .map((e) => e.toString())
                                .toList();
                            final primaryBrand = brands.isNotEmpty
                                ? brands.first
                                : m['molecule'].toString();
                            final purposeMap =
                                (m['purpose'] as Map<String, String>?) ?? {};
                            final purposePreview =
                                purposeMap[lang] ?? purposeMap['en'] ?? '';
                            final strength = (m['strength'] ?? '').toString();
                            final form = (m['form'] ?? '').toString();

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => MedicineDetailScreen(
                                        medicineId: m['id'].toString(),
                                        brandDisplay: primaryBrand,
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
                                child: SectionCard(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primarySoft,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '#${index + 1}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              m['molecule']
                                                  .toString()
                                                  .toUpperCase(),
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.ink,
                                              ),
                                            ),
                                          ),
                                          if (strength.isNotEmpty &&
                                              strength != 'NA')
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 6,
                                              ),
                                              child: Chip(
                                                label: Text(strength),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                            ),
                                          Chip(
                                            label: Text(form.toUpperCase()),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                        ],
                                      ),
                                      if (brands.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          AppStrings.tf(lang, 'brands_prefix', {
                                            'brands': brands.join(", "),
                                          }),
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.secondary,
                                          ),
                                        ),
                                      ],
                                      if (purposePreview.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          purposePreview,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: filteredInters.length,
                          itemBuilder: (context, index) {
                            final inter = filteredInters[index];
                            final isMajor = inter['severity'] == 'major';
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: SectionCard(
                                backgroundColor: isMajor
                                    ? AppColors.dangerSoft
                                    : AppColors.warningSoft,
                                borderColor: isMajor
                                    ? const Color(0xFFE7A9A6)
                                    : const Color(0xFFE7C785),
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isMajor
                                                ? AppColors.danger
                                                : AppColors.warning,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '#${index + 1} • ${inter["severity"].toString().toUpperCase()}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            '${inter["molecule_a"].toString().toUpperCase()} + ${inter["molecule_b"].toString().toUpperCase()}',
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _adviceFor(inter),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
