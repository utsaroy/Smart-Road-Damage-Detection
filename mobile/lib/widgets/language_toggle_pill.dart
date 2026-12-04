import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/locale_service.dart';
import '../core/theme.dart';

/// Compact bilingual toggle pill (`EN` <-> `বাংলা`) for auth and header bars.
class LanguageTogglePill extends StatelessWidget {
  const LanguageTogglePill({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocaleService.instance,
      builder: (context, _) {
        final loc = LocaleService.instance;
        final isBn = loc.isBangla;

        return Material(
          color: AppTheme.cardLight,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () async {
              HapticFeedback.selectionClick();
              await loc.toggleLanguage();
              if (!context.mounted) return;
              final msg = loc.isBangla
                  ? loc.t('language_switched_bn')
                  : loc.t('language_switched_en');
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      msg,
                      style: loc.isBangla
                          ? GoogleFonts.tiroBangla(color: Colors.white)
                          : null,
                    ),
                    duration: const Duration(milliseconds: 1400),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppTheme.borderMedium, width: 1.2),
                boxShadow: AppTheme.cardShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.translate_rounded,
                    size: 16,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isBn ? 'English' : 'বাংলা',
                    style: GoogleFonts.tiroBangla(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

