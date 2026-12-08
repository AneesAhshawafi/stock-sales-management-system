import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';

void main() {
  group('AppFailure', () {
    test(
      'provides exact Arabic error messages from ui_ux_specification.md §10',
      () {
        expect(const EmptyProductNameFailure().message, 'أدخل اسم المنتج.');
        expect(
          const InvalidQuantityFailure().message,
          'أدخل كمية أكبر من صفر.',
        );
        expect(
          const InsufficientStockFailure().message,
          'الكمية المطلوبة أكبر من الرصيد المتاح.',
        );
        expect(
          const InsufficientCashFailure().message,
          'المبلغ أكبر من رصيد الخزنة.',
        );
        expect(
          const ConsumableNotSaleableFailure().message,
          'لا يمكن بيع هذا المنتج لأنه مصنف كمستلزم استهلاكي.',
        );
        expect(
          const TransactionAbortedFailure().message,
          'تعذر حفظ العملية. لم يتم تغيير الأرصدة.',
        );
      },
    );

    test('covers duplicate unit, opening balance, zero-opening, and backup failures', () {
      const duplicateUnit = DuplicateUnitFailure(unitName: 'كيس');
      expect(duplicateUnit.unitName, 'كيس');
      expect(duplicateUnit.message, AppErrorMessages.duplicateUnit);

      const dupProductOpening = DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.product,
        productId: 42,
      );
      expect(dupProductOpening.target, OpeningBalanceTarget.product);
      expect(dupProductOpening.productId, 42);
      expect(
        dupProductOpening.message,
        AppErrorMessages.duplicateProductOpening,
      );

      const dupCashOpening = DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.cashbox,
      );
      expect(dupCashOpening.target, OpeningBalanceTarget.cashbox);
      expect(dupCashOpening.message, AppErrorMessages.duplicateCashboxOpening);

      const zeroProductConfirm = ZeroOpeningConfirmationRequiredFailure(
        target: OpeningBalanceTarget.product,
        productId: 7,
        productName: 'سكر',
      );
      expect(zeroProductConfirm.target, OpeningBalanceTarget.product);
      expect(zeroProductConfirm.productName, 'سكر');
      expect(
        zeroProductConfirm.message,
        AppErrorMessages.productZeroOpeningConfirmation,
      );

      const zeroCashConfirm = ZeroOpeningConfirmationRequiredFailure(
        target: OpeningBalanceTarget.cashbox,
      );
      expect(
        zeroCashConfirm.message,
        AppErrorMessages.cashboxZeroOpeningConfirmation,
      );

      const corruptedBackup = CorruptedBackupFailure();
      expect(corruptedBackup.message, AppErrorMessages.corruptedBackup);
    });

    test('supports exhaustive pattern matching and structured context', () {
      final failures = <AppFailure>[
        const EmptyProductNameFailure(),
        const UnitRequiredFailure(),
        const DuplicateUnitFailure(),
        const EmptyWarehouseNameFailure(),
        const DuplicateWarehouseFailure(),
        const InvalidQuantityFailure(),
        const InvalidAmountFailure(),
        const InvalidPriceFailure(),
        const EmptyInvoiceFailure(),
        const ValidationFailure(message: 'تحقق مخصص'),
        InsufficientStockFailure(
          productId: 1,
          productName: 'أرز',
          availableQuantity: ScaledQuantity.fromInt(2),
          requestedQuantity: ScaledQuantity.fromInt(5),
        ),
        const InsufficientCashFailure(
          availableBalance: Money(1000),
          requestedAmount: Money(2500),
        ),
        const ConsumableNotSaleableFailure(productId: 2),
        const InactiveEntityFailure(),
        const DuplicateOpeningBalanceFailure(
          target: OpeningBalanceTarget.product,
        ),
        const ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.cashbox,
        ),
        const AlreadyReversedFailure(),
        const CannotDeleteReferencedRecordFailure(),
        const NotFoundFailure(),
        const AttachmentLimitExceededFailure(),
        const DocumentStorageFailure(),
        const CorruptedBackupFailure(),
        const IncompatibleBackupVersionFailure(),
        const DuplicateProductFailure(),
        const TransactionAbortedFailure(),
        const UnexpectedFailure(),
      ];

      for (final failure in failures) {
        expect(failure, isA<Exception>());
        expect(failure.message.trim(), isNotEmpty);
        expect(failure.code.trim(), isNotEmpty);

        final resolvedCode = switch (failure) {
          EmptyProductNameFailure() => failure.code,
          DuplicateProductFailure() => failure.code,
          UnitRequiredFailure() => failure.code,
          DuplicateUnitFailure() => failure.code,
          EmptyWarehouseNameFailure() => failure.code,
          DuplicateWarehouseFailure() => failure.code,
          InvalidQuantityFailure() => failure.code,
          InvalidAmountFailure() => failure.code,
          InvalidPriceFailure() => failure.code,
          EmptyInvoiceFailure() => failure.code,
          ValidationFailure() => failure.code,
          InsufficientStockFailure() => failure.code,
          InsufficientCashFailure() => failure.code,
          ConsumableNotSaleableFailure() => failure.code,
          InactiveEntityFailure() => failure.code,
          DuplicateOpeningBalanceFailure() => failure.code,
          ZeroOpeningConfirmationRequiredFailure() => failure.code,
          AlreadyReversedFailure() => failure.code,
          CannotDeleteReferencedRecordFailure() => failure.code,
          NotFoundFailure() => failure.code,
          AttachmentLimitExceededFailure() => failure.code,
          DocumentStorageFailure() => failure.code,
          CorruptedBackupFailure() => failure.code,
          IncompatibleBackupVersionFailure() => failure.code,
          TransactionAbortedFailure() => failure.code,
          UnexpectedFailure() => failure.code,
        };
        expect(resolvedCode, failure.code);
      }
    });
  });
}
