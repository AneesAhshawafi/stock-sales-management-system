import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  testWidgets('bundles offline Cairo Regular, Medium, and Bold TTF assets', (
    tester,
  ) async {
    const fontPaths = <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Medium.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ];

    for (final path in fontPaths) {
      final data = await rootBundle.load(path);
      expect(data.lengthInBytes, greaterThan(0), reason: '$path should load');
    }
  });

  test(
    'provides all Lucide icons specified in visual_identity_guide.md §3',
    () {
      const mappedIcons = <String, IconData>{
        'layout-dashboard': LucideIcons.layoutDashboard,
        'package': LucideIcons.package,
        'boxes': LucideIcons.boxes,
        'package-plus': LucideIcons.packagePlus,
        'package-minus': LucideIcons.packageMinus,
        'shopping-cart': LucideIcons.shoppingCart,
        'receipt-text': LucideIcons.receiptText,
        'wallet': LucideIcons.wallet,
        'arrow-up-right': LucideIcons.arrowUpRight,
        'landmark': LucideIcons.landmark,
        'chart-column': LucideIcons.chartColumn,
        'file-image': LucideIcons.fileImage,
        'search': LucideIcons.search,
        'settings': LucideIcons.settings,
        'database-backup': LucideIcons.databaseBackup,
        'plus': LucideIcons.plus,
        'pencil': LucideIcons.pencil,
        'arrow-right': LucideIcons.arrowRight,
        'check': LucideIcons.check,
        'alert-triangle': LucideIcons.alertTriangle,
      };

      expect(mappedIcons, hasLength(20));
      for (final entry in mappedIcons.entries) {
        expect(entry.value.codePoint, isPositive, reason: entry.key);
      }
    },
  );
}
