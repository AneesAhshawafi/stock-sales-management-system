import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';

/// Persistent RTL side navigation drawer matching the app's visual identity.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  void _navigate(BuildContext context, String route) {
    Navigator.of(context).pop();
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.card,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: AppSpacing.pagePadding,
              decoration: const BoxDecoration(
                color: AppColors.background,
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                    child: Image.asset(
                      'assets/logo/logo.png',
                      width: 48,
                      height: 48,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'مِداد المحاسبي',
                          style: AppTypography.titleMedium.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'إدارة المخزون والمبيعات والخزنة',
                          style: AppTypography.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                children: <Widget>[
                  _DrawerItem(
                    icon: LucideIcons.package,
                    label: 'المنتجات',
                    onTap: () => _navigate(context, AppRoutes.products),
                  ),
                  _DrawerItem(
                    icon: LucideIcons.ruler,
                    label: 'وحدات القياس',
                    onTap: () => _navigate(context, AppRoutes.units),
                  ),
                  _DrawerItem(
                    icon: LucideIcons.settings,
                    label: 'الإعدادات',
                    onTap: () => _navigate(context, AppRoutes.settings),
                  ),
                  _DrawerItem(
                    icon: LucideIcons.databaseBackup,
                    label: 'النسخ الاحتياطي والاستعادة',
                    onTap: () => _navigate(context, AppRoutes.backupRestore),
                  ),
                  const Divider(height: AppSpacing.lg),
                  _DrawerItem(
                    icon: LucideIcons.info,
                    label: 'عن التطبيق',
                    onTap: () => _navigate(context, AppRoutes.aboutApp),
                  ),
                  _DrawerItem(
                    icon: LucideIcons.code2,
                    label: 'عن المطوّر',
                    onTap: () => _navigate(context, AppRoutes.aboutDeveloper),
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

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 20, color: AppColors.primary),
      title: Text(label, style: AppTypography.titleSmall),
      onTap: onTap,
    );
  }
}
