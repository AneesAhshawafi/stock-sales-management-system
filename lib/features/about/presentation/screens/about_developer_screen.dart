import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

import '../services/external_link_launcher.dart';

/// Standalone «عن المطوّر» screen with interactive email, dialer, and WhatsApp
/// contact options.
class AboutDeveloperScreen extends ConsumerWidget {
  const AboutDeveloperScreen({super.key});

  static const String developerName = 'م. أنيس عامر الشوافي';
  static const String developerEmail = '4nis.dev@gmail.com';
  static const String developerPhone = '+967776434968';
  static const String developerPhoneDigits = '967776434968';

  Future<void> _launchEmail(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(externalLinkLauncherProvider)
        .openEmail(developerEmail);
    if (!ok && context.mounted) {
      _showError(context, 'تعذر فتح تطبيق البريد الإلكتروني.');
    }
  }

  Future<void> _showPhoneOptions(BuildContext context, WidgetRef ref) async {
    final choice = await showDialog<_PhoneAction>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('كيف تحب تتواصل معنا؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.phone, color: AppColors.primary),
              title: const Text('اتصال'),
              onTap: () => Navigator.of(dialogContext).pop(_PhoneAction.call),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                LucideIcons.messageCircle,
                color: AppColors.secondary,
              ),
              title: const Text('مراسلة عبر واتساب'),
              onTap: () =>
                  Navigator.of(dialogContext).pop(_PhoneAction.whatsapp),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );

    if (choice == null || !context.mounted) return;
    final launcher = ref.read(externalLinkLauncherProvider);
    switch (choice) {
      case _PhoneAction.call:
        final ok = await launcher.openPhoneDialer(developerPhone);
        if (!ok && context.mounted) {
          _showError(context, 'تعذر فتح تطبيق الاتصال.');
        }
      case _PhoneAction.whatsapp:
        final ok = await launcher.openWhatsApp(developerPhoneDigits);
        if (!ok && context.mounted) {
          _showError(context, 'تعذر فتح واتساب أو المتصفح.');
        }
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('عن المطوّر'),
        leading: IconButton(
          tooltip: 'رجوع',
          icon: const Icon(LucideIcons.arrowRight),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    AppSpacing.cardRadiusLarge,
                  ),
                  child: Image.asset(
                    'assets/logo/logo.png',
                    width: 88,
                    height: 88,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'مِداد المحاسبي',
                  style: AppTypography.titleMedium.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'تطوير وبرمجة: $developerName',
                  style: AppTypography.titleSmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            onTap: () => _launchEmail(context, ref),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.mail,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('البريد الإلكتروني', style: AppTypography.bodySmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        developerEmail,
                        style: AppTypography.titleSmall.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  LucideIcons.chevronLeft,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            onTap: () => _showPhoneOptions(context, ref),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.secondarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.phone,
                    size: 20,
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('الهاتف', style: AppTypography.bodySmall),
                      const SizedBox(height: AppSpacing.xs),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          developerPhone,
                          style: AppTypography.titleSmall.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  LucideIcons.chevronLeft,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _PhoneAction { call, whatsapp }
