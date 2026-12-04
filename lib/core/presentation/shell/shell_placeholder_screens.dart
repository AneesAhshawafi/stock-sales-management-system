import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

/// Clean dashboard placeholder screen to be replaced when the home/dashboard
/// feature is implemented.
class HomePlaceholderScreen extends StatelessWidget {
  const HomePlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الرئيسية'),
        actions: const <Widget>[_MoreMenuAction()],
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'رصيد الخزنة الحالي',
                        style: AppTypography.titleMedium,
                      ),
                    ),
                    const SemanticBadge.approved(label: 'مفعّل'),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '0 ر.ي',
                  style: AppTypography.numericLarge.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'ملخص النشاط اليومي والتنبيهات سيظهر هنا عند تفعيل الوحدات.',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            onTap: () => context.push(AppRoutes.more),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.menu,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('المزيد والإدارة', style: AppTypography.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'المنتجات، وحدات القياس، الإعدادات، والنسخ الاحتياطي',
                        style: AppTypography.bodySmall,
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

/// Clean placeholder screen for primary bottom-navigation sections prior to
/// feature implementation.
class TabPlaceholderScreen extends StatelessWidget {
  const TabPlaceholderScreen({
    required this.title,
    required this.icon,
    required this.description,
    super.key,
  });

  final String title;
  final IconData icon;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const <Widget>[_MoreMenuAction()],
      ),
      body: Padding(
        padding: AppSpacing.pagePadding,
        child: EmptyStateView(
          icon: icon,
          title: title,
          description: description,
        ),
      ),
    );
  }
}

/// Secondary navigation hub (`/more`) exposing Products, Units, Settings, and
/// Backup/Restore.
class MorePlaceholderScreen extends StatelessWidget {
  const MorePlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const entries = <_MoreMenuEntry>[
      _MoreMenuEntry(
        route: AppRoutes.products,
        title: 'المنتجات',
        subtitle: 'إدارة البضائع القابلة للبيع والمستلزمات الاستهلاكية',
        icon: LucideIcons.package,
      ),
      _MoreMenuEntry(
        route: AppRoutes.units,
        title: 'وحدات القياس',
        subtitle: 'تعريف وإدارة وحدات القياس المعتمدة للمنتجات',
        icon: LucideIcons.ruler,
      ),
      _MoreMenuEntry(
        route: AppRoutes.settings,
        title: 'الإعدادات',
        subtitle: 'إدارة المستخدم المحلي وإعدادات التشغيل',
        icon: LucideIcons.settings,
      ),
      _MoreMenuEntry(
        route: AppRoutes.backupRestore,
        title: 'النسخ الاحتياطي والاستعادة',
        subtitle: 'حفظ نسخة احتياطية كاملة مع المستندات أو استعادتها',
        icon: LucideIcons.databaseBackup,
      ),
      _MoreMenuEntry(
        route: AppRoutes.aboutApp,
        title: 'عن التطبيق',
        subtitle: 'التعريف بتطبيق مِداد المحاسبي وإمكاناته',
        icon: LucideIcons.info,
      ),
      _MoreMenuEntry(
        route: AppRoutes.aboutDeveloper,
        title: 'عن المطوّر',
        subtitle: 'بيانات المطور وخيارات التواصل المباشر',
        icon: LucideIcons.code2,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('المزيد'),
        leading: const _RtlBackButton(),
      ),
      body: ListView.separated(
        padding: AppSpacing.pagePadding,
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) {
          final item = entries[index];
          return AppCard(
            onTap: () => context.push(item.route),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  alignment: Alignment.center,
                  child: Icon(item.icon, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(item.title, style: AppTypography.titleSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(item.subtitle, style: AppTypography.bodySmall),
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
          );
        },
      ),
    );
  }
}

/// Clean placeholder screen for secondary routes (`/products`, `/units`,
/// `/settings`, `/backup-restore`).
class SecondaryPlaceholderScreen extends StatelessWidget {
  const SecondaryPlaceholderScreen({
    required this.title,
    required this.icon,
    required this.description,
    super.key,
  });

  final String title;
  final IconData icon;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), leading: const _RtlBackButton()),
      body: Padding(
        padding: AppSpacing.pagePadding,
        child: EmptyStateView(
          icon: icon,
          title: title,
          description: description,
        ),
      ),
    );
  }
}

class _MoreMenuAction extends StatelessWidget {
  const _MoreMenuAction();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'المزيد',
      icon: const Icon(LucideIcons.menu),
      onPressed: () => context.push(AppRoutes.more),
    );
  }
}

class _RtlBackButton extends StatelessWidget {
  const _RtlBackButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'رجوع',
      icon: const Icon(LucideIcons.arrowRight),
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.home);
        }
      },
    );
  }
}

class _MoreMenuEntry {
  const _MoreMenuEntry({
    required this.route,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String route;
  final String title;
  final String subtitle;
  final IconData icon;
}
