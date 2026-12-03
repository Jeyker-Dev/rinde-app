import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/keep_together.dart';
import 'package:ahorra_app/features/goals/domain/goal.dart';
import 'package:ahorra_app/features/goals/domain/goal_rules.dart';
import 'package:ahorra_app/features/goals/domain/goals_repository.dart';
import 'package:ahorra_app/features/goals/presentation/goals_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _largeTextScaleThreshold = 1.5;

/// Full-screen form to create a new savings or investment goal in USD.
class CreateGoalScreen extends ConsumerStatefulWidget {
  const CreateGoalScreen({
    super.key,
    required this.repository,
    required this.today,
    required this.onSaved,
  });

  static const nameFieldKey = Key('create_goal_name_field');
  static const savingsOptionKey = Key('create_goal_kind_savings');
  static const investmentOptionKey = Key('create_goal_kind_investment');
  static const targetFieldKey = Key('create_goal_target_field');
  static const targetDateFieldKey = Key('create_goal_target_date_field');
  static const clearTargetDateButtonKey = Key('create_goal_clear_date_button');
  static const noteFieldKey = Key('create_goal_note_field');

  final GoalsRepository repository;
  final DateTime today;
  final VoidCallback onSaved;

  @override
  ConsumerState<CreateGoalScreen> createState() => _CreateGoalScreenState();
}

class _CreateGoalScreenState extends ConsumerState<CreateGoalScreen> {
  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickTargetDate(DateTime? currentDate) async {
    final normalizedToday = normalizeGoalCalendarDate(widget.today);
    final initialDate = currentDate ?? normalizedToday;
    final firstDate = initialDate.isBefore(normalizedToday)
        ? initialDate
        : normalizedToday;

    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(
        initialDate.year,
        initialDate.month,
        initialDate.day,
      ),
      firstDate: DateTime(firstDate.year, firstDate.month, firstDate.day),
      lastDate: DateTime(normalizedToday.year + 50, 12, 31),
    );
    if (picked == null || !mounted) return;
    ref.read(createGoalControllerProvider.notifier).setTargetDate(picked);
  }

  Future<void> _save() async {
    final saved = await ref
        .read(createGoalControllerProvider.notifier)
        .submit(widget.repository);
    if (saved && mounted) {
      widget.onSaved();
    }
  }

  void _cancel() {
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(createGoalControllerProvider);
    final controller = ref.read(createGoalControllerProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: state.isSaving ? null : _cancel,
          tooltip: 'Back',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('New goal'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Name', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        TextField(
                          key: CreateGoalScreen.nameFieldKey,
                          controller: _nameController,
                          enabled: !state.isSaving,
                          maxLines: 1,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          onChanged: controller.setNameText,
                          decoration: InputDecoration(
                            hintText: 'e.g. Emergency fund',
                            errorText: state.nameError,
                            errorMaxLines: 3,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text('Type', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 10),
                        _GoalKindSelector(
                          selected: state.kind,
                          enabled: !state.isSaving,
                          errorText: state.kindError,
                          onSelect: controller.selectKind,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Target (USD)',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _TargetAmountCard(
                          controller: _targetController,
                          enabled: !state.isSaving,
                          errorText: state.targetError,
                          onChanged: controller.setTargetText,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Target date (optional)',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _TargetDateField(
                          date: state.targetDate,
                          enabled: !state.isSaving,
                          onTap: () => _pickTargetDate(state.targetDate),
                          onClear: () => controller.setTargetDate(null),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Note (optional)',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: CreateGoalScreen.noteFieldKey,
                          controller: _noteController,
                          enabled: !state.isSaving,
                          minLines: 1,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          onChanged: controller.setNoteText,
                          decoration: InputDecoration(
                            hintText: 'Add a note',
                            errorText: state.noteError,
                            errorMaxLines: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _BottomActionBar(
                    isSaving: state.isSaving,
                    submitError: state.submitError,
                    onSave: _save,
                    onCancel: _cancel,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GoalKindSelector extends StatelessWidget {
  const _GoalKindSelector({
    required this.selected,
    required this.enabled,
    required this.errorText,
    required this.onSelect,
  });

  final GoalKind? selected;
  final bool enabled;
  final String? errorText;
  final ValueChanged<GoalKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _GoalKindTile(
              key: CreateGoalScreen.savingsOptionKey,
              label: 'Savings',
              icon: Icons.savings_outlined,
              selected: selected == GoalKind.savings,
              hasError: errorText != null,
              onTap: enabled ? () => onSelect(GoalKind.savings) : null,
            ),
            _GoalKindTile(
              key: CreateGoalScreen.investmentOptionKey,
              label: 'Investment',
              icon: Icons.trending_up,
              selected: selected == GoalKind.investment,
              hasError: errorText != null,
              onTap: enabled ? () => onSelect(GoalKind.investment) : null,
            ),
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.error_outline, size: 16, color: colors.negative),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  errorText!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.negative,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _GoalKindTile extends StatelessWidget {
  const _GoalKindTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.hasError,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool hasError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final accent = theme.colorScheme.primary;
    final borderColor = selected
        ? accent
        : hasError
        ? colors.negative
        : colors.outlineControl;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent.withValues(alpha: 0.12) : colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
              border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected ? accent : theme.colorScheme.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check, size: 16, color: accent),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TargetAmountCard extends StatelessWidget {
  const _TargetAmountCard({
    required this.controller,
    required this.enabled,
    required this.errorText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? errorText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        border: errorText == null ? null : Border.all(color: colors.negative),
      ),
      child: TextField(
        key: CreateGoalScreen.targetFieldKey,
        controller: controller,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        onChanged: onChanged,
        style: AhorraTheme.money(theme.textTheme.displayLarge),
        decoration: InputDecoration(
          prefixText: '\$ ',
          prefixStyle: AhorraTheme.money(
            theme.textTheme.displayLarge,
          )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          hintText: '0,00',
          hintStyle: AhorraTheme.money(
            theme.textTheme.displayLarge,
          )?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          errorText: errorText,
          errorMaxLines: 3,
        ),
      ),
    );
  }
}

class _TargetDateField extends StatelessWidget {
  const _TargetDateField({
    required this.date,
    required this.enabled,
    required this.onTap,
    required this.onClear,
  });

  final DateTime? date;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final label = date == null
        ? 'No target date'
        : keepTogether(DateFormat('E d MMM yyyy', 'en_US').format(date!));

    return Material(
      key: CreateGoalScreen.targetDateFieldKey,
      color: colors.surfaceCard,
      borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.only(left: 14, right: 6, top: 4, bottom: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
            border: Border.all(color: colors.outlineControl),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: date == null
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (date != null)
                IconButton(
                  key: CreateGoalScreen.clearTargetDateButtonKey,
                  onPressed: enabled ? onClear : null,
                  tooltip: 'Clear target date',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    Icons.close,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(
                    Icons.keyboard_arrow_down,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({
    required this.isSaving,
    required this.submitError,
    required this.onSave,
    required this.onCancel,
  });

  final bool isSaving;
  final String? submitError;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.ahorraColors;
    final stackButtons =
        MediaQuery.textScalerOf(context).scale(1.0) >= _largeTextScaleThreshold;

    final cancelButton = OutlinedButton(
      onPressed: isSaving ? null : onCancel,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
        ),
      ),
      child: const Text('Cancel'),
    );

    final saveButton = FilledButton(
      onPressed: isSaving ? null : onSave,
      child: const Text('Save goal'),
    );

    return Container(
      color: colors.surfaceHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (submitError != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.negative.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AhorraTheme.cardRadius),
                    border: Border.all(
                      color: colors.negative.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: colors.negative,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          submitError!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.negative,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (stackButtons) ...[
                saveButton,
                const SizedBox(height: 8),
                cancelButton,
              ] else
                Row(
                  children: [
                    Expanded(child: cancelButton),
                    const SizedBox(width: 12),
                    Expanded(child: saveButton),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
