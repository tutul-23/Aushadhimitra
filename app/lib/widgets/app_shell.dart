import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_strings.dart';
import '../core/db_service.dart';

class AppColors {
  static const canvas = Color(0xFFF4F7F6);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFD8E3E0);
  static const primary = Color(0xFF0B5D51);
  static const primarySoft = Color(0xFFE6F3F0);
  static const secondary = Color(0xFF1F4E79);
  static const secondarySoft = Color(0xFFEAF2FA);
  static const warning = Color(0xFF9A5B00);
  static const warningSoft = Color(0xFFFFF6E5);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFDECEC);
  static const success = Color(0xFF1B6E3A);
  static const successSoft = Color(0xFFE9F6EE);
  static const ink = Color(0xFF111C1A);
  static const muted = Color(0xFF4F615E);
}

/// Centered max-width layout wrapper with optional draft-data notice and R7 disclaimer.
class AppPageScaffold extends StatelessWidget {
  final String title;
  final String lang;
  final DbService dbService;
  final List<Widget>? actions;
  final Widget child;
  final bool showBack;
  final bool showDraftBadgeInHeader;

  const AppPageScaffold({
    super.key,
    required this.title,
    required this.lang,
    required this.dbService,
    required this.child,
    this.actions,
    this.showBack = true,
    this.showDraftBadgeInHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        if (canPop) ...[
                          IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back),
                            color: AppColors.ink,
                            tooltip: MaterialLocalizations.of(context)
                                .backButtonTooltip,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: AppColors.primarySoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.health_and_safety,
                                  color: AppColors.primary,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  title,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.ink,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 20,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              if (showDraftBadgeInHeader &&
                                  dbService.hasUnverifiedData) ...[
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.warningSoft,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                        color: const Color(0xFFE7C785)),
                                  ),
                                  child: Text(
                                    kDebugMode
                                        ? AppStrings.t(
                                            lang, 'draft_badge_debug')
                                        : AppStrings.t(lang, 'draft_badge'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (actions != null) ...[
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: actions!,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: child,
              ),
            ),
          ),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.warningSoft,
              border: Border(top: BorderSide(color: Color(0xFFE7D3A3))),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 18,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        AppStrings.t(lang, 'disclaimer'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  const SectionCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderColor,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      padding: padding,
      child: child,
    );
  }
}

class LangBadgeToggle extends StatelessWidget {
  final String lang;
  final ValueChanged<String> onChanged;

  const LangBadgeToggle({
    super.key,
    required this.lang,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppStrings.t(lang, 'language_label'),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _pill('EN', 'en'),
            _pill('हिन्दी', 'hi'),
            _pill('ಕನ್ನಡ', 'kn'),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, String code) {
    final active = lang == code;
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => onChanged(code),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
