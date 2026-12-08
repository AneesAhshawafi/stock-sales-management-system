import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/semantic_badge.dart';

import '../../domain/entities/ledger_status.dart';
import '../../domain/entities/movement_direction.dart';
import '../../domain/entities/stock_movement_type.dart';

/// Semantic badge displaying [StockMovementType] with Lucide icon and Arabic
/// text label (`رصيد افتتاحي` / `توريد` / `تصريف` / `تحويل مخزني` / `مبيعات` / `تصحيح`).
class StockMovementTypeBadge extends StatelessWidget {
  const StockMovementTypeBadge({required this.type, super.key});

  final StockMovementType type;

  @override
  Widget build(BuildContext context) {
    return switch (type) {
      StockMovementType.opening => SemanticBadge(
        label: type.arabicLabel,
        icon: LucideIcons.boxes,
        tone: SemanticTone.neutral,
      ),
      StockMovementType.receipt => SemanticBadge(
        label: type.arabicLabel,
        icon: LucideIcons.packagePlus,
        tone: SemanticTone.incoming,
      ),
      StockMovementType.issue => SemanticBadge(
        label: type.arabicLabel,
        icon: LucideIcons.packageMinus,
        tone: SemanticTone.outgoing,
      ),
      StockMovementType.sale => const SemanticBadge.sale(),
      StockMovementType.transfer => SemanticBadge(
        label: type.arabicLabel,
        icon: LucideIcons.arrowLeftRight,
        tone: SemanticTone.neutral,
      ),
      StockMovementType.correction => SemanticBadge(
        label: type.arabicLabel,
        icon: LucideIcons.rotateCcw,
        tone: SemanticTone.warning,
      ),
    };
  }
}

/// Semantic badge explicitly labeling stock direction (`كمية داخلة` or
/// `كمية خارجة`) alongside its icon.
class MovementDirectionBadge extends StatelessWidget {
  const MovementDirectionBadge({required this.direction, super.key});

  final MovementDirection direction;

  @override
  Widget build(BuildContext context) {
    return switch (direction) {
      MovementDirection.inDirection => const SemanticBadge.incoming(),
      MovementDirection.outDirection => const SemanticBadge.outgoing(),
    };
  }
}

/// Semantic badge for [LedgerStatus] (`معتمدة` / `معكوسة` / `مسودة`).
class LedgerStatusBadge extends StatelessWidget {
  const LedgerStatusBadge({required this.status, super.key});

  final LedgerStatus status;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      LedgerStatus.posted => const SemanticBadge.approved(),
      LedgerStatus.reversed => SemanticBadge(
        label: status.arabicLabel,
        icon: LucideIcons.rotateCcw,
        tone: SemanticTone.neutral,
      ),
      LedgerStatus.draft => SemanticBadge(
        label: status.arabicLabel,
        icon: LucideIcons.pencil,
        tone: SemanticTone.warning,
      ),
    };
  }
}
