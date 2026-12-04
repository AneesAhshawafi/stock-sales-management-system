import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/app/app.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_motion.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/core/router/app_router.dart';
import 'package:stock_sales_management_system/core/router/app_routes.dart';
import 'package:stock_sales_management_system/main.dart';

void main() {
  group('MainApp shell, RTL, and theme', () {
    testWidgets('configures explicit Arabic RTL locale and layout direction', (
      tester,
    ) async {
      await tester.pumpWidget(const MainApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Directionality.of(scaffoldContext), TextDirection.rtl);
      expect(Localizations.localeOf(scaffoldContext), const Locale('ar'));

      final navBar = find.byType(NavigationBar);
      expect(navBar, findsOneWidget);

      final homeTabCenter = tester.getCenter(
        find.descendant(of: navBar, matching: find.text('الرئيسية')),
      );
      final reportsTabCenter = tester.getCenter(
        find.descendant(of: navBar, matching: find.text('التقارير')),
      );
      expect(homeTabCenter.dx, greaterThan(reportsTabCenter.dx));
    });

    testWidgets('applies exact AppColors and offline Cairo typography', (
      tester,
    ) async {
      await tester.pumpWidget(const MainApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      final theme = Theme.of(scaffoldContext);

      expect(theme.useMaterial3, isTrue);
      expect(theme.scaffoldBackgroundColor, AppColors.background);
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF8FAFC));
      expect(theme.colorScheme.primary, AppColors.primary);
      expect(theme.colorScheme.primary, const Color(0xFF2563EB));
      expect(theme.colorScheme.secondary, AppColors.secondary);
      expect(theme.colorScheme.secondary, const Color(0xFF0F766E));
      expect(theme.colorScheme.error, AppColors.error);
      expect(theme.colorScheme.error, const Color(0xFFDC2626));
      expect(theme.colorScheme.surface, AppColors.card);
      expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
      expect(theme.colorScheme.onSurface, AppColors.textPrimary);
      expect(theme.colorScheme.onSurface, const Color(0xFF1E293B));
      expect(theme.colorScheme.onSurfaceVariant, AppColors.textSecondary);
      expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF64748B));
      expect(theme.colorScheme.outline, AppColors.border);
      expect(theme.colorScheme.outline, const Color(0xFFE2E8F0));
      expect(AppColors.warning, const Color(0xFFD97706));

      expect(theme.cardTheme.elevation, 0);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Cairo');
      expect(theme.textTheme.titleLarge?.fontFamily, 'Cairo');
      expect(
        AppTypography.numericLarge.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    testWidgets(
      'renders all 5 bottom tabs with Lucide icons and switches tabs',
      (tester) async {
        await tester.pumpWidget(const MainApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final navBarFinder = find.byType(NavigationBar);
        expect(navBarFinder, findsOneWidget);

        const expectedTabs = <({String label, IconData icon})>[
          (label: 'الرئيسية', icon: LucideIcons.layoutDashboard),
          (label: 'المبيعات', icon: LucideIcons.shoppingCart),
          (label: 'المخزون', icon: LucideIcons.boxes),
          (label: 'الخزنة', icon: LucideIcons.wallet),
          (label: 'التقارير', icon: LucideIcons.chartColumn),
        ];

        for (var i = 0; i < expectedTabs.length; i++) {
          final tab = expectedTabs[i];
          final tabLabelFinder = find.descendant(
            of: navBarFinder,
            matching: find.text(tab.label),
          );
          expect(tabLabelFinder, findsOneWidget);
          expect(
            find.descendant(of: navBarFinder, matching: find.byIcon(tab.icon)),
            findsOneWidget,
          );

          await tester.tap(tabLabelFinder);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          final navBarWidget = tester.widget<NavigationBar>(navBarFinder);
          expect(navBarWidget.selectedIndex, i);
          expect(find.text(tab.label), findsWidgets);
        }
      },
    );

    testWidgets(
      'navigates to /more and /products and supports RTL back navigation',
      (tester) async {
        await tester.pumpWidget(const MainApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.byTooltip('المزيد').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('المزيد'), findsOneWidget);
        expect(find.text('المنتجات'), findsOneWidget);
        expect(find.text('وحدات القياس'), findsOneWidget);
        expect(find.text('الإعدادات'), findsOneWidget);
        expect(find.text('النسخ الاحتياطي والاستعادة'), findsOneWidget);

        await tester.tap(find.text('المنتجات'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('المنتجات'), findsWidgets);
        expect(find.text('إضافة منتج'), findsOneWidget);
        expect(find.text('بضاعة قابلة للبيع'), findsOneWidget);

        await tester.tap(find.byIcon(LucideIcons.arrowRight));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('المزيد'), findsOneWidget);
      },
    );

    testWidgets(
      'supports direct secondary routes for units, settings, backup',
      (tester) async {
        final router = createAppRouter(initialLocation: AppRoutes.units);
        await tester.pumpWidget(StockSalesApp(router: router));
        await tester.pumpAndSettle();
        expect(find.text('وحدات القياس'), findsWidgets);

        router.go(AppRoutes.settings);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('الإعدادات'), findsWidgets);

        router.go(AppRoutes.backupRestore);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('النسخ الاحتياطي والاستعادة'), findsWidgets);
      },
    );
  });

  group('Core presentation widgets', () {
    testWidgets(
      'LabeledInputField renders label above input, unit badge, and validation error',
      (tester) async {
        final formKey = GlobalKey<FormState>();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Padding(
                  padding: AppSpacing.pagePadding,
                  child: Form(
                    key: formKey,
                    child: LabeledInputField(
                      label: 'الكمية',
                      hintText: 'أدخل الكمية',
                      unitLabel: 'كجم',
                      isRequired: true,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'أدخل كمية أكبر من صفر.';
                        }
                        return null;
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final labelBottom = tester.getBottomLeft(find.text('الكمية')).dy;
        final inputTop = tester.getTopLeft(find.byType(TextFormField)).dy;
        expect(labelBottom, lessThan(inputTop));
        expect(find.text('*'), findsOneWidget);
        expect(find.text('كجم'), findsOneWidget);

        expect(formKey.currentState!.validate(), isFalse);
        await tester.pump();
        expect(find.text('أدخل كمية أكبر من صفر.'), findsOneWidget);
      },
    );

    testWidgets('SemanticBadge always renders both icon and Arabic text', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Column(
                children: [
                  SemanticBadge.incoming(),
                  SemanticBadge.outgoing(),
                  SemanticBadge.cashIn(),
                  SemanticBadge.cashOut(),
                  SemanticBadge.sale(),
                  SemanticBadge.lowStock(),
                  SemanticBadge.approved(),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('كمية داخلة'), findsOneWidget);
      expect(find.byIcon(LucideIcons.packagePlus), findsOneWidget);

      expect(find.text('كمية خارجة'), findsOneWidget);
      expect(find.byIcon(LucideIcons.packageMinus), findsOneWidget);

      expect(find.text('مبلغ داخل'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowDownLeft), findsOneWidget);

      expect(find.text('مبلغ خارج'), findsOneWidget);
      expect(find.byIcon(LucideIcons.arrowUpRight), findsOneWidget);

      expect(find.text('مبيعات'), findsOneWidget);
      expect(find.byIcon(LucideIcons.shoppingCart), findsOneWidget);

      expect(find.text('مخزون منخفض'), findsOneWidget);
      expect(find.byIcon(LucideIcons.alertTriangle), findsOneWidget);

      expect(find.text('معتمدة'), findsOneWidget);
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
    });

    testWidgets(
      'action buttons meet 48px touch target and ConfirmActionDialog resolves choices',
      (tester) async {
        bool? confirmed;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      PrimaryButton(
                        label: 'حفظ',
                        onPressed: () async {
                          confirmed = await ConfirmActionDialog.show(
                            context,
                            title: 'اعتماد العملية',
                            message: 'هل تريد تأكيد الإجراء؟',
                            isDestructive: true,
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SecondaryButton(label: 'إلغاء', onPressed: () {}),
                      const SizedBox(height: AppSpacing.sm),
                      DangerButton(label: 'حذف', onPressed: () {}),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          tester.getSize(find.byType(PrimaryButton)).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(
          tester.getSize(find.byType(SecondaryButton)).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(
          tester.getSize(find.byType(DangerButton)).height,
          greaterThanOrEqualTo(48.0),
        );

        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();

        expect(find.text('اعتماد العملية'), findsOneWidget);
        expect(find.text('هل تريد تأكيد الإجراء؟'), findsOneWidget);

        await tester.tap(find.text('تأكيد'));
        await tester.pumpAndSettle();

        expect(confirmed, isTrue);
      },
    );
  });

  group('Reduced motion behavior', () {
    testWidgets(
      'collapses AppMotion, MotionStateSwitcher, and route transition durations when disableAnimations is true',
      (tester) async {
        late Duration resolvedPage;
        late Duration resolvedCard;
        late Duration resolvedFeedback;
        late Duration transitionPageDuration;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) {
                  resolvedPage = AppMotion.pageTransitionOf(context);
                  resolvedCard = AppMotion.cardAppearOf(context);
                  resolvedFeedback = AppMotion.feedbackOf(context);
                  final page = buildRtlTransitionPage<void>(
                    context: context,
                    key: const ValueKey<String>('test-page'),
                    child: const SizedBox.shrink(),
                  );
                  transitionPageDuration = page.transitionDuration;

                  return const MotionStateSwitcher(
                    child: Text('حالة ثابتة', key: ValueKey<String>('state-1')),
                  );
                },
              ),
            ),
          ),
        );

        expect(resolvedPage, Duration.zero);
        expect(resolvedCard, Duration.zero);
        expect(resolvedFeedback, Duration.zero);
        expect(transitionPageDuration, Duration.zero);

        final switcher = tester.widget<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );
        expect(switcher.duration, Duration.zero);
        expect(switcher.reverseDuration, Duration.zero);
      },
    );

    testWidgets(
      'uses moderate non-zero durations when animations are enabled',
      (tester) async {
        late Duration resolvedPage;
        late Duration resolvedCard;
        late Duration resolvedFeedback;

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: false),
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) {
                  resolvedPage = AppMotion.pageTransitionOf(context);
                  resolvedCard = AppMotion.cardAppearOf(context);
                  resolvedFeedback = AppMotion.feedbackOf(context);
                  return const MotionStateSwitcher(child: SizedBox.shrink());
                },
              ),
            ),
          ),
        );

        expect(resolvedPage, const Duration(milliseconds: 220));
        expect(resolvedCard, const Duration(milliseconds: 180));
        expect(resolvedFeedback, const Duration(milliseconds: 200));

        final switcher = tester.widget<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );
        expect(switcher.duration, const Duration(milliseconds: 200));
      },
    );
  });
}
