import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/app_strings.dart';
import '../core/db_service.dart';
import '../core/matcher.dart';
import '../core/my_medicine_list.dart';
import '../core/tts_service.dart';
import '../widgets/app_shell.dart';
import 'medicine_detail_screen.dart';

/// R6: User must always confirm the matched medicine. No auto-accept.
class ConfirmMedicineScreen extends StatefulWidget {
  final String query;
  final MatchResult result;
  final String lang;
  final ValueChanged<String>? onLangChanged;
  final DbService dbService;
  final ExplainClient explainClient;
  final MyMedicineList myMedicineList;
  final TtsService ttsService;

  const ConfirmMedicineScreen({
    super.key,
    required this.query,
    required this.result,
    required this.lang,
    this.onLangChanged,
    required this.dbService,
    required this.explainClient,
    required this.myMedicineList,
    required this.ttsService,
  });

  @override
  State<ConfirmMedicineScreen> createState() => _ConfirmMedicineScreenState();
}

class _ConfirmMedicineScreenState extends State<ConfirmMedicineScreen> {
  Map<String, Map<String, dynamic>> _medMeta = {};
  late String _lang;

  @override
  void initState() {
    super.initState();
    _lang = widget.lang;
    _loadMetadata();
  }

  Future<void> _loadMetadata() async {
    final ids = widget.result.candidates.map((c) => c.medicineId).toList();
    final meta = await widget.dbService.getMedicinesByIds(ids);
    if (mounted) setState(() => _medMeta = meta);
  }

  void _openDetail(MatchCandidate c) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MedicineDetailScreen(
          medicineId: c.medicineId,
          brandDisplay: c.matchedBrand,
          lang: _lang,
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
  }

  @override
  Widget build(BuildContext context) {
    final lang = _lang;
    final candidates = widget.result.candidates;
    final isNotFound = widget.result.action == 'not_found' || candidates.isEmpty;
    final isSingleConfirm =
        widget.result.action == 'confirm' && candidates.isNotEmpty;

    return AppPageScaffold(
      title: AppStrings.t(lang, 'confirm_title'),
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
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search, color: AppColors.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppStrings.tf(lang, 'search_query_label', {'q': widget.query}),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (isNotFound)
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
                      Text(
                        AppStrings.t(lang, 'not_found_title'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppStrings.t(lang, 'not_found_body'),
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(AppStrings.t(lang, 'back_to_search')),
                  ),
                ],
              ),
            )
          else if (isSingleConfirm) ...[
            Text(
              AppStrings.t(lang, 'is_this'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            _CandidateCard(
              candidate: candidates.first,
              meta: _medMeta[candidates.first.medicineId],
              lang: lang,
              buttonLabel: AppStrings.t(lang, 'confirm_btn'),
              onConfirm: () => _openDetail(candidates.first),
              highlighted: true,
            ),
            if (candidates.length > 1) ...[
              const SizedBox(height: 20),
              Text(
                AppStrings.t(lang, 'other_matches'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              for (final c in candidates.skip(1))
                _CandidateCard(
                  candidate: c,
                  meta: _medMeta[c.medicineId],
                  lang: lang,
                  buttonLabel: AppStrings.t(lang, 'confirm_btn'),
                  onConfirm: () => _openDetail(c),
                ),
            ],
          ] else ...[
            Text(
              AppStrings.t(lang, 'which_med'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            for (final c in candidates)
              _CandidateCard(
                candidate: c,
                meta: _medMeta[c.medicineId],
                lang: lang,
                buttonLabel: AppStrings.t(lang, 'confirm_btn'),
                onConfirm: () => _openDetail(c),
              ),
          ],
        ],
      ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  final MatchCandidate candidate;
  final Map<String, dynamic>? meta;
  final String lang;
  final String buttonLabel;
  final VoidCallback onConfirm;
  final bool highlighted;

  const _CandidateCard({
    required this.candidate,
    required this.meta,
    required this.lang,
    required this.buttonLabel,
    required this.onConfirm,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final mol = meta?['molecule']?.toString().toUpperCase() ?? '';
    final strength = meta?['strength']?.toString() ?? '';
    final form = meta?['form']?.toString() ?? '';
    final compLine =
        [mol, strength, form].where((s) => s.isNotEmpty).join(' • ');
    final pct = (candidate.score * 100).clamp(0, 100).round();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        backgroundColor:
            highlighted ? AppColors.primarySoft : AppColors.surface,
        borderColor: highlighted ? AppColors.primary : AppColors.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    candidate.matchedBrand,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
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
                    AppStrings.tf(lang, 'match_pct', {'pct': pct}),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            if (compLine.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                compLine,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: onConfirm,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
