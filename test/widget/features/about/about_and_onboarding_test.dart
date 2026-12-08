import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/app/app.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/about/presentation/screens/about_app_screen.dart';
import 'package:stock_sales_management_system/features/about/presentation/screens/about_developer_screen.dart';
import 'package:stock_sales_management_system/features/about/presentation/services/external_link_launcher.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/presentation/screens/welcome_onboarding_screen.dart';
import 'package:stock_sales_management_system/main.dart';

class _InMemoryOnboardingSettingsRepository implements SettingsRepository {
  LocalUser activeUser = const LocalUser(
    id: 1,
    displayName: LocalUser.defaultPrimaryDisplayName,
    isActive: true,
  );
  bool onboardingCompleted = false;

  @override
  Future<AppSettingsState> getAppSettings() async {
    return AppSettingsState(
      activeUserId: activeUser.id,
      requireReceiptDocument: false,
      currency: 'YER',
      schemaVersion: 1,
      onboardingCompleted: onboardingCompleted,
    );
  }

  @override
  Future<LocalUser?> getUserById(int userId) async =>
      userId == activeUser.id ? activeUser : null;

  @override
  Future<List<LocalUser>> getUsers() async => <LocalUser>[activeUser];

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    activeUser = activeUser.copyWith(displayName: displayName);
    return activeUser;
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    onboardingCompleted = completed;
  }

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) async =>
      warehouseId == 1;

  @override
  Future<void> setSalesWarehouseId(int warehouseId) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<LocalUser> createUser(String displayName) =>
      throw UnimplementedError();

  @override
  Future<void> deleteUser(int userId) => throw UnimplementedError();

  @override
  Future<bool> hasLedgerReferences(int userId) async => false;

  @override
  Future<void> setActiveUserId(int userId) => throw UnimplementedError();

  @override
  Future<void> setRequireReceiptDocument(bool required) =>
      throw UnimplementedError();

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) => throw UnimplementedError();
}

class _FakeExternalLinkLauncher implements ExternalLinkLauncher {
  String? lastEmail;
  String? lastPhone;
  String? lastWhatsApp;

  @override
  Future<bool> openEmail(String email) async {
    lastEmail = email;
    return true;
  }

  @override
  Future<bool> openPhoneDialer(String phoneNumber) async {
    lastPhone = phoneNumber;
    return true;
  }

  @override
  Future<bool> openWhatsApp(String internationalDigitsOnly) async {
    lastWhatsApp = internationalDigitsOnly;
    return true;
  }
}

Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  group('About screens, Drawer navigation, and Welcome onboarding', () {
    testWidgets(
      'Drawer opens from HomeScreen and navigates to AboutAppScreen and AboutDeveloperScreen',
      (tester) async {
        await tester.pumpWidget(const MainApp());
        await _pumpTransition(tester);

        final drawerButton = find.byTooltip('القائمة الجانبية');
        expect(drawerButton, findsOneWidget);
        await tester.tap(drawerButton);
        await _pumpTransition(tester);

        expect(find.text('عن التطبيق'), findsOneWidget);
        expect(find.text('عن المطوّر'), findsOneWidget);

        await tester.tap(find.text('عن التطبيق'));
        await _pumpTransition(tester);

        expect(find.byType(AboutAppScreen), findsOneWidget);
        expect(find.text('مِداد المحاسبي'), findsOneWidget);
        expect(
          find.textContaining('تطبيق محاسبي يساعد أصحاب الأنشطة التجارية'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('رجوع'));
        await _pumpTransition(tester);

        await tester.tap(find.byTooltip('القائمة الجانبية'));
        await _pumpTransition(tester);
        await tester.tap(find.text('عن المطوّر'));
        await _pumpTransition(tester);

        expect(find.byType(AboutDeveloperScreen), findsOneWidget);
        expect(find.textContaining('م. أنيس عامر الشوافي'), findsOneWidget);
        expect(find.text('4nis.dev@gmail.com'), findsOneWidget);
        expect(find.text('+967776434968'), findsOneWidget);
      },
    );

    testWidgets(
      'AboutDeveloperScreen triggers email, phone dialer, WhatsApp, and cancel dialog',
      (tester) async {
        final fakeLauncher = _FakeExternalLinkLauncher();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              externalLinkLauncherProvider.overrideWithValue(fakeLauncher),
            ],
            child: const MaterialApp(
              locale: Locale('ar'),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: AboutDeveloperScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('4nis.dev@gmail.com'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.lastEmail, '4nis.dev@gmail.com');

        // Phone tap -> Cancel
        await tester.tap(find.text('+967776434968'));
        await tester.pumpAndSettle();
        expect(find.text('كيف تحب تتواصل معنا؟'), findsOneWidget);
        expect(find.text('اتصال'), findsOneWidget);
        expect(find.text('مراسلة عبر واتساب'), findsOneWidget);
        expect(find.text('إلغاء'), findsOneWidget);

        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.lastPhone, isNull);
        expect(fakeLauncher.lastWhatsApp, isNull);

        // Phone tap -> Call
        await tester.tap(find.text('+967776434968'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اتصال'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.lastPhone, '+967776434968');

        // Phone tap -> WhatsApp
        await tester.tap(find.text('+967776434968'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('مراسلة عبر واتساب'));
        await tester.pumpAndSettle();
        expect(fakeLauncher.lastWhatsApp, '967776434968');
      },
    );

    testWidgets(
      'First launch shows WelcomeOnboardingScreen, blocks empty name, saves name, and skips on subsequent launch',
      (tester) async {
        final repo = _InMemoryOnboardingSettingsRepository();

        // First launch: onboarding_completed is false -> WelcomeOnboardingScreen
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsRepositoryProvider.overrideWith((ref) async => repo),
            ],
            child: const StockSalesApp(),
          ),
        );
        await _pumpTransition(tester);

        expect(find.byType(WelcomeOnboardingScreen), findsOneWidget);
        expect(find.text('مِداد المحاسبي'), findsOneWidget);
        expect(find.text('مرحبًا بك في مِداد المحاسبي'), findsOneWidget);
        expect(
          find.text('سيظهر هذا الاسم في التقارير وبعض بيانات العمليات.'),
          findsOneWidget,
        );

        // Empty / whitespace name blocked
        await tester.enterText(find.byType(TextField), '   ');
        await tester.tap(find.text('متابعة'));
        await _pumpTransition(tester);
        expect(find.text('أدخل اسم المستخدم.'), findsOneWidget);
        expect(find.byType(WelcomeOnboardingScreen), findsOneWidget);

        // Valid name proceeds into app shell
        await tester.enterText(find.byType(TextField), 'سالم التاجر');
        await tester.tap(find.text('متابعة'));
        await _pumpTransition(tester);

        expect(repo.onboardingCompleted, isTrue);
        expect(repo.activeUser.displayName, 'سالم التاجر');
        expect(find.byType(WelcomeOnboardingScreen), findsNothing);
        expect(find.text('الرئيسية'), findsWidgets);

        // Unmount first instance cleanly before simulating restart
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpTransition(tester);

        // Second launch with persisted repository state -> skips WelcomeOnboardingScreen
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              settingsRepositoryProvider.overrideWith((ref) async => repo),
            ],
            child: const StockSalesApp(),
          ),
        );
        await _pumpTransition(tester);

        expect(find.byType(WelcomeOnboardingScreen), findsNothing);
        expect(find.text('الرئيسية'), findsWidgets);
      },
    );
  });
}
