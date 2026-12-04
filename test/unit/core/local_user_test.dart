import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

void main() {
  group('LocalUser', () {
    test(
      'supports value equality, copyWith, and default primary user constants',
      () {
        expect(LocalUser.defaultPrimaryUserId, 1);
        expect(LocalUser.defaultPrimaryDisplayName, 'المستخدم الرئيسي');

        const user = LocalUser(
          id: LocalUser.defaultPrimaryUserId,
          displayName: LocalUser.defaultPrimaryDisplayName,
          isActive: true,
        );

        expect(
          user,
          const LocalUser(
            id: 1,
            displayName: 'المستخدم الرئيسي',
            isActive: true,
          ),
        );
        expect(
          user.copyWith(displayName: 'أحمد', isActive: false),
          const LocalUser(id: 1, displayName: 'أحمد', isActive: false),
        );
      },
    );
  });
}
