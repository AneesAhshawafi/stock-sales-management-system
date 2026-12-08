import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';

import 'cash_direction.dart';
import 'cash_transaction_status.dart';
import 'cash_transaction_type.dart';

/// Immutable chronological cashbox ledger entry derived from `cash_transactions`
/// joined with `users` and optional `documents` metadata.
class CashLedgerEntry {
  const CashLedgerEntry({
    required this.id,
    required this.transactionType,
    required this.direction,
    required this.occurredAt,
    required this.amount,
    required this.description,
    required this.saleId,
    required this.reversedId,
    required this.balanceBefore,
    required this.balanceAfter,
    required this.createdByUserId,
    required this.createdByDisplayName,
    required this.status,
    required this.createdAt,
    this.attachment,
    this.attachments = const <DocumentAttachment>[],
  });

  final int id;
  final CashTransactionType transactionType;
  final CashDirection direction;
  final DateTime occurredAt;
  final Money amount;
  final String? description;
  final int? saleId;
  final int? reversedId;
  final Money balanceBefore;
  final Money balanceAfter;
  final int createdByUserId;
  final String createdByDisplayName;
  final CashTransactionStatus status;
  final DateTime createdAt;
  final DocumentAttachment? attachment;
  final List<DocumentAttachment> attachments;

  /// Effective list of attachments for display, supporting both multi-image
  /// lists and legacy single-attachment entries.
  List<DocumentAttachment> get effectiveAttachments => attachments.isNotEmpty
      ? attachments
      : (attachment != null
            ? <DocumentAttachment>[attachment!]
            : const <DocumentAttachment>[]);

  /// Whether this entry can be directly edited in-place from details.
  bool get canBeEdited =>
      status == CashTransactionStatus.posted &&
      transactionType != CashTransactionType.correction &&
      transactionType != CashTransactionType.sale;

  /// Whether this entry is a posted non-correction cashbox transaction with a
  /// positive amount that can be reversed directly or via its linked source.
  bool get isReversible =>
      status == CashTransactionStatus.posted &&
      transactionType != CashTransactionType.correction &&
      amount.isPositive;

  /// Whether this entry may be reversed directly from the Cashbox screen
  /// (sales are reversed via their originating invoice to keep stock & cash in sync).
  bool get canReverseFromCashbox =>
      isReversible && transactionType != CashTransactionType.sale;

  CashLedgerEntry copyWith({
    int? id,
    CashTransactionType? transactionType,
    CashDirection? direction,
    DateTime? occurredAt,
    Money? amount,
    String? description,
    bool clearDescription = false,
    int? saleId,
    bool clearSaleId = false,
    int? reversedId,
    bool clearReversedId = false,
    Money? balanceBefore,
    Money? balanceAfter,
    int? createdByUserId,
    String? createdByDisplayName,
    CashTransactionStatus? status,
    DateTime? createdAt,
    DocumentAttachment? attachment,
    bool clearAttachment = false,
    List<DocumentAttachment>? attachments,
  }) {
    return CashLedgerEntry(
      id: id ?? this.id,
      transactionType: transactionType ?? this.transactionType,
      direction: direction ?? this.direction,
      occurredAt: occurredAt ?? this.occurredAt,
      amount: amount ?? this.amount,
      description: clearDescription ? null : (description ?? this.description),
      saleId: clearSaleId ? null : (saleId ?? this.saleId),
      reversedId: clearReversedId ? null : (reversedId ?? this.reversedId),
      balanceBefore: balanceBefore ?? this.balanceBefore,
      balanceAfter: balanceAfter ?? this.balanceAfter,
      createdByUserId: createdByUserId ?? this.createdByUserId,
      createdByDisplayName: createdByDisplayName ?? this.createdByDisplayName,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      attachment: clearAttachment ? null : (attachment ?? this.attachment),
      attachments: attachments ?? this.attachments,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CashLedgerEntry &&
            other.id == id &&
            other.transactionType == transactionType &&
            other.direction == direction &&
            other.occurredAt == occurredAt &&
            other.amount == amount &&
            other.description == description &&
            other.saleId == saleId &&
            other.reversedId == reversedId &&
            other.balanceBefore == balanceBefore &&
            other.balanceAfter == balanceAfter &&
            other.createdByUserId == createdByUserId &&
            other.createdByDisplayName == createdByDisplayName &&
            other.status == status &&
            other.createdAt == createdAt &&
            other.attachment == attachment &&
            _docListEquals(other.attachments, attachments));
  }

  @override
  int get hashCode => Object.hash(
    id,
    transactionType,
    direction,
    occurredAt,
    amount,
    description,
    saleId,
    reversedId,
    balanceBefore,
    balanceAfter,
    createdByUserId,
    createdByDisplayName,
    status,
    createdAt,
    attachment,
    Object.hashAll(attachments),
  );

  @override
  String toString() {
    return 'CashLedgerEntry(id: $id, type: $transactionType, '
        'direction: $direction, occurredAt: $occurredAt, amount: $amount, '
        'before: $balanceBefore, after: $balanceAfter, status: $status)';
  }
}

bool _docListEquals(List<DocumentAttachment> a, List<DocumentAttachment> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
