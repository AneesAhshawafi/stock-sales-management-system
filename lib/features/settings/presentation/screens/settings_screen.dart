import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/settings/presentation/controllers/settings_controller.dart';

/// Settings screen for local user switching/management, receipt document
/// attachment policy, currency/schema info, and navigation to Backup & Restore.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.onOpenBackupRestore});

  /// Optional callback invoked when the user taps the Backup & Restore card.
  final VoidCallback? onOpenBackupRestore;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _userNameController = TextEditingController();
  String? _addUserError;
  bool _isSubmittingUser = false;

  @override
  void dispose() {
    _userNameController.dispose();
    super.dispose();
  }

  Future<void> _handleAddUser() async {
    if (_isSubmittingUser) return;
    setState(() {
      _isSubmittingUser = true;
      _addUserError = null;
    });

    final error = await ref
        .read(settingsControllerProvider.notifier)
        .createUser(_userNameController.text);

    if (!mounted) return;
    setState(() {
      _isSubmittingUser = false;
      _addUserError = error;
    });

    if (error == null) {
      _userNameController.clear();
      _showFeedback('تمت إضافة المستخدم بنجاح.');
    }
  }

  Future<void> _handleSetActiveUser(int userId) async {
    final error = await ref
        .read(settingsControllerProvider.notifier)
        .setActiveUser(userId);
    if (!mounted) return;
    if (error != null) {
      _showFeedback(error, isError: true);
    } else {
      _showFeedback('تم تغيير المستخدم النشط.');
    }
  }

  Future<void> _handleToggleUserActive(LocalUser user) async {
    final error = await ref
        .read(settingsControllerProvider.notifier)
        .toggleUserActive(userId: user.id, isActive: !user.isActive);
    if (!mounted) return;
    if (error != null) {
      _showFeedback(error, isError: true);
    }
  }

  Future<void> _handleRenameUser(LocalUser user) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RenameUserDialog(
        initialName: user.displayName,
        onSave: (newName) => ref
            .read(settingsControllerProvider.notifier)
            .renameUser(userId: user.id, displayName: newName),
      ),
    );
    if (saved == true && mounted) {
      _showFeedback('تم تحديث اسم المستخدم.');
    }
  }

  Future<void> _handleToggleRequireReceiptDocument(bool value) async {
    final error = await ref
        .read(settingsControllerProvider.notifier)
        .setRequireReceiptDocument(value);
    if (!mounted) return;
    if (error != null) {
      _showFeedback(error, isError: true);
    }
  }

  void _showFeedback(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.error : AppColors.textPrimary,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(settingsControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: asyncState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: AppSpacing.pagePadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'تعذر تحميل الإعدادات.',
                  style: AppTypography.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                PrimaryButton(
                  label: 'إعادة المحاولة',
                  onPressed: () =>
                      ref.read(settingsControllerProvider.notifier).refresh(),
                ),
              ],
            ),
          ),
        ),
        data: (viewState) => _buildContent(viewState),
      ),
    );
  }

  Widget _buildContent(SettingsViewState viewState) {
    final settings = viewState.settings;
    final lastBackupLabel = settings.lastBackupAt != null
        ? '${IsoDate.formatDate(settings.lastBackupAt!)} • ${IsoDate.formatTimeHm(settings.lastBackupAt!)}'
        : 'لم تُنشأ بعد';

    return ListView(
      padding: AppSpacing.pagePadding,
      children: [
        // 1. Local users & active switcher
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    LucideIcons.users,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('المستخدمون المحليون', style: AppTypography.titleMedium),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'اختر المستخدم النشط الذي تُنسب إليه عمليات المبيعات والمخزون والخزنة.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              ...viewState.users.map(
                (user) => _UserRow(
                  user: user,
                  isCurrentActive: user.id == settings.activeUserId,
                  onSelectActive: () => _handleSetActiveUser(user.id),
                  onRename: () => _handleRenameUser(user),
                  onToggleActive: () => _handleToggleUserActive(user),
                ),
              ),
              const Divider(height: AppSpacing.xl),
              LabeledInputField(
                label: 'إضافة مستخدم محلي جديد',
                hintText: 'مثال: أمين المخزن',
                controller: _userNameController,
                errorText: _addUserError,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _handleAddUser(),
              ),
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(
                label: 'إضافة مستخدم',
                icon: LucideIcons.userPlus,
                isLoading: _isSubmittingUser,
                isFullWidth: true,
                onPressed: _handleAddUser,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // 2. Receipt document attachment policy
        AppCard(
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'إلزامية صورة مستند التوريد',
              style: AppTypography.titleMedium,
            ),
            subtitle: Text(
              'عند التفعيل، يتطلب اعتماد حركة التوريد إرفاق صورة مستند.',
              style: AppTypography.bodySmall,
            ),
            value: settings.requireReceiptDocument,
            onChanged: _handleToggleRequireReceiptDocument,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // 3. Backup & Restore shortcut (when provided by router)
        if (widget.onOpenBackupRestore != null) ...[
          AppCard(
            onTap: widget.onOpenBackupRestore,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    LucideIcons.hardDriveDownload,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'النسخ الاحتياطي والاستعادة',
                        style: AppTypography.titleMedium,
                      ),
                      Text(
                        'حفظ أو استعادة قاعدة البيانات والصور عبر ملف خارجي',
                        style: AppTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  LucideIcons.chevronLeft,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // 4. Currency & Schema info
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('معلومات النظام', style: AppTypography.titleMedium),
              const SizedBox(height: AppSpacing.md),
              _InfoRow(label: 'العملة المعتمدة', value: 'ريال يمني (ر.ي)'),
              const Divider(height: AppSpacing.lg),
              _InfoRow(
                label: 'إصدار قاعدة البيانات',
                value: 'v${settings.schemaVersion}',
              ),
              const Divider(height: AppSpacing.lg),
              _InfoRow(label: 'آخر نسخة احتياطية', value: lastBackupLabel),
            ],
          ),
        ),
      ],
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.isCurrentActive,
    required this.onSelectActive,
    required this.onRename,
    required this.onToggleActive,
  });

  final LocalUser user;
  final bool isCurrentActive;
  final VoidCallback onSelectActive;
  final VoidCallback onRename;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isCurrentActive ? AppColors.primarySurface : AppColors.card,
        borderRadius: BorderRadius.circular(AppSpacing.controlRadius),
        border: Border.all(
          color: isCurrentActive ? AppColors.primary : AppColors.border,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'تعيين كمستخدم نشط',
            onPressed: user.isActive && !isCurrentActive
                ? onSelectActive
                : null,
            icon: Icon(
              isCurrentActive ? LucideIcons.checkCircle2 : LucideIcons.circle,
              color: isCurrentActive
                  ? AppColors.primary
                  : (user.isActive
                        ? AppColors.textSecondary
                        : AppColors.border),
              size: 20,
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: user.isActive && !isCurrentActive ? onSelectActive : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.displayName, style: AppTypography.titleSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (isCurrentActive)
                        const SemanticBadge(
                          label: 'المستخدم النشط',
                          icon: LucideIcons.userCheck,
                          tone: SemanticTone.info,
                        ),
                      if (!user.isActive)
                        const SemanticBadge(
                          label: 'معطل',
                          icon: LucideIcons.ban,
                          tone: SemanticTone.neutral,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'تعديل الاسم',
            onPressed: onRename,
            icon: const Icon(
              LucideIcons.pencil,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ),
          TextButton(
            onPressed: onToggleActive,
            child: Text(user.isActive ? 'تعطيل' : 'تفعيل'),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        Text(value, style: AppTypography.numericBody),
      ],
    );
  }
}

class _RenameUserDialog extends StatefulWidget {
  const _RenameUserDialog({required this.initialName, required this.onSave});

  final String initialName;
  final Future<String?> Function(String newName) onSave;

  @override
  State<_RenameUserDialog> createState() => _RenameUserDialogState();
}

class _RenameUserDialogState extends State<_RenameUserDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(_controller.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تعديل اسم المستخدم'),
      content: LabeledInputField(
        label: 'اسم المستخدم',
        hintText: 'أدخل الاسم الجديد',
        controller: _controller,
        errorText: _error,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: _saving ? null : _submit,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
