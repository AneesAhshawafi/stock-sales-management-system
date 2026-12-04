import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/presentation/screens/settings_screen.dart';

class _InMemorySettingsRepository implements SettingsRepository {
  final Map<int, LocalUser> users = <int, LocalUser>{
    1: const LocalUser(
      id: 1,
      displayName: LocalUser.defaultPrimaryDisplayName,
      isActive: true,
    ),
  };
  int _nextId = 2;
  AppSettingsState settings = const AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 1,
  );

  @override
  Future<LocalUser> createUser(String displayName) async {
    final user = LocalUser(
      id: _nextId++,
      displayName: displayName,
      isActive: true,
    );
    users[user.id] = user;
    return user;
  }

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    final existing = users[userId]!;
    final updated = existing.copyWith(displayName: displayName);
    users[userId] = updated;
    return updated;
  }

  @override
  Future<void> deleteUser(int userId) async {
    users.remove(userId);
  }

  @override
  Future<AppSettingsState> getAppSettings() async => settings;

  @override
  Future<LocalUser?> getUserById(int userId) async => users[userId];

  @override
  Future<List<LocalUser>> getUsers() async => users.values.toList();

  @override
  Future<bool> hasLedgerReferences(int userId) async => false;

  @override
  Future<void> setActiveUserId(int userId) async {
    settings = settings.copyWith(activeUserId: userId);
  }

  @override
  Future<void> setRequireReceiptDocument(bool required) async {
    settings = settings.copyWith(requireReceiptDocument: required);
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    settings = settings.copyWith(onboardingCompleted: completed);
  }

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) async {
    final updated = users[userId]!.copyWith(isActive: isActive);
    users[userId] = updated;
    return updated;
  }
}

Widget _buildTestApp({
  required SettingsRepository repository,
  VoidCallback? onOpenBackupRestore,
}) {
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(AsyncData(repository)),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: SettingsScreen(onOpenBackupRestore: onOpenBackupRestore),
    ),
  );
}

void main() {
  testWidgets(
    'displays users, adds new user, toggles receipt policy, and blocks disabling active user',
    (tester) async {
      final repo = _InMemorySettingsRepository();
      await tester.pumpWidget(_buildTestApp(repository: repo));
      await tester.pumpAndSettle();

      expect(find.text(LocalUser.defaultPrimaryDisplayName), findsOneWidget);
      expect(find.text('ريال يمني (ر.ي)'), findsOneWidget);
      expect(find.text('v1'), findsOneWidget);

      // Trying to disable the currently active user shows an Arabic error.
      await tester.tap(find.text('تعطيل').first);
      await tester.pumpAndSettle();
      expect(find.text('لا يمكن تعطيل المستخدم النشط حالياً.'), findsOneWidget);

      // Add a new user.
      await tester.enterText(find.byType(TextFormField), 'أمين المخزن');
      await tester.tap(find.text('إضافة مستخدم'));
      await tester.pumpAndSettle();
      expect(find.text('أمين المخزن'), findsOneWidget);

      // Rename the newly added user cleanly without controller disposal errors.
      await tester.tap(find.byTooltip('تعديل الاسم').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        ),
        'محاسب المبيعات',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('محاسب المبيعات'), findsOneWidget);

      // Toggle require_receipt_document switch.
      final switchFinder = find.byType(Switch);
      await tester.ensureVisible(switchFinder);
      await tester.pumpAndSettle();
      // Dismiss any active snackbar before tapping the switch.
      ScaffoldMessenger.of(tester.element(switchFinder)).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(switchFinder).value, isFalse);
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(switchFinder).value, isTrue);
      expect(repo.settings.requireReceiptDocument, isTrue);
    },
  );
}
