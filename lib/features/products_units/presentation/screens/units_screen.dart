import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

import '../../domain/entities/unit_of_measure.dart';
import '../providers/units_providers.dart';
import '../widgets/products_units_back_button.dart';

/// Measurement units management screen (`/units`).
class UnitsScreen extends ConsumerStatefulWidget {
  const UnitsScreen({super.key});

  @override
  ConsumerState<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends ConsumerState<UnitsScreen> {
  final TextEditingController _nameController = TextEditingController();
  final Set<int> _busyUnitIds = <int>{};
  String? _nameError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _nameError = null;
    });

    try {
      final created = await ref
          .read(unitsListProvider.notifier)
          .createUnit(_nameController.text);
      if (!mounted) return;
      _nameController.clear();
      FocusScope.of(context).unfocus();
      setState(() {
        _isSubmitting = false;
        _nameError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تمت إضافة وحدة القياس "${created.name}" برقم #${created.id}.',
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _nameError = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _nameError = AppErrorMessages.unexpected;
      });
    }
  }

  Future<void> _toggleUnit(UnitOfMeasure unit) async {
    if (_busyUnitIds.contains(unit.id)) return;

    if (unit.isActive) {
      final confirmed = await ConfirmActionDialog.show(
        context,
        title: 'تعطيل وحدة القياس',
        message:
            'سيتم تعطيل "${unit.name}" ولن تظهر في قائمة الوحدات عند إضافة منتجات جديدة، مع بقاء المنتجات والعمليات المرتبطة بها محفوظة.',
        confirmLabel: 'تعطيل',
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _busyUnitIds.add(unit.id);
    });

    try {
      final updated = await ref
          .read(unitsListProvider.notifier)
          .toggleActive(unit);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isActive
                ? 'تم تفعيل وحدة القياس "${updated.name}".'
                : 'تم تعطيل وحدة القياس "${updated.name}".',
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) {
        setState(() {
          _busyUnitIds.remove(unit.id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unitsAsync = ref.watch(unitsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('وحدات القياس'),
        leading: const ProductsUnitsBackButton(),
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: <Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('إضافة وحدة قياس جديدة', style: AppTypography.titleMedium),
                const SizedBox(height: AppSpacing.md),
                LabeledInputField(
                  label: 'اسم وحدة القياس',
                  hintText: 'مثال: حبة، كيس، كرتون، كيلو',
                  isRequired: true,
                  controller: _nameController,
                  errorText: _nameError,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_nameError != null) {
                      setState(() {
                        _nameError = null;
                      });
                    }
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'ينشئ النظام معرّف الوحدة تلقائياً عند الحفظ، وتُعطّل الوحدات بدلاً من حذفها.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                PrimaryButton(
                  label: 'إضافة وحدة',
                  icon: LucideIcons.plus,
                  isFullWidth: true,
                  isLoading: _isSubmitting,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          unitsAsync.when(
            loading: () => const EmptyStateView(
              icon: LucideIcons.ruler,
              title: 'جاري تحميل وحدات القياس...',
            ),
            error: (error, _) => EmptyStateView(
              icon: LucideIcons.alertTriangle,
              title: 'تعذر تحميل وحدات القياس',
              description: error is AppFailure
                  ? error.message
                  : AppErrorMessages.unexpected,
              actionLabel: 'إعادة المحاولة',
              actionIcon: LucideIcons.refreshCw,
              onAction: () => ref.invalidate(unitsListProvider),
            ),
            data: (units) {
              if (units.isEmpty) {
                return const EmptyStateView(
                  icon: LucideIcons.ruler,
                  title: 'لا توجد وحدات قياس معرفة',
                  description: 'أضف وحدة قياس أعلاه للبدء في تعريف المنتجات.',
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'الوحدات المعرفة (${units.length})',
                    style: AppTypography.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (var i = 0; i < units.length; i++) ...[
                    _UnitCard(
                      unit: units[i],
                      isBusy: _busyUnitIds.contains(units[i].id),
                      onToggle: () => _toggleUnit(units[i]),
                    ),
                    if (i < units.length - 1)
                      const SizedBox(height: AppSpacing.md),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({
    required this.unit,
    required this.isBusy,
    required this.onToggle,
  });

  final UnitOfMeasure unit;
  final bool isBusy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(unit.name, style: AppTypography.titleMedium),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    unit.isActive
                        ? const SemanticBadge(
                            label: 'نشطة',
                            icon: LucideIcons.check,
                            tone: SemanticTone.success,
                          )
                        : const SemanticBadge(
                            label: 'معطلة',
                            icon: LucideIcons.ban,
                            tone: SemanticTone.neutral,
                          ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'المعرّف: #${unit.id}',
                  style: AppTypography.asTabular(AppTypography.bodySmall),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          SecondaryButton(
            label: unit.isActive ? 'تعطيل' : 'تفعيل',
            icon: unit.isActive ? LucideIcons.ban : LucideIcons.check,
            isLoading: isBusy,
            onPressed: onToggle,
          ),
        ],
      ),
    );
  }
}
