import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/time_formatter.dart';
import '../../models/reminder_item.dart';
import '../../state/app_controller.dart';

class AddReminderSheet extends StatefulWidget {
  const AddReminderSheet({
    super.key,
    required this.controller,
    this.existing,
    this.initialTitle,
    this.initialDateTime,
    this.initialCategory,
    this.sourceNotificationId,
  });

  final AppController controller;
  final ReminderItem? existing;
  final String? initialTitle;
  final DateTime? initialDateTime;
  final ReminderCategory? initialCategory;
  final String? sourceNotificationId;

  @override
  State<AddReminderSheet> createState() => _AddReminderSheetState();
}

class _AddReminderSheetState extends State<AddReminderSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late final TextEditingController _amountController;
  late DateTime _selectedDateTime;
  late ReminderCategory _selectedCategory;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(
      text: existing?.title ?? widget.initialTitle ?? '',
    );
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _amountController = TextEditingController(
      text: existing?.amountLabel ?? '',
    );
    _selectedDateTime =
        existing?.scheduledAt ??
        widget.initialDateTime ??
        DateTime.now().add(const Duration(hours: 1));
    _selectedCategory =
        existing?.category ??
        widget.initialCategory ??
        ReminderCategory.personal;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.accentPeach,
              onPrimary: AppColors.textOnPeach,
              surface: AppColors.surfaceCard,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _selectedDateTime.hour,
        _selectedDateTime.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.accentPeach,
              onPrimary: AppColors.textOnPeach,
              surface: AppColors.surfaceCard,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null) return;
    setState(() {
      _selectedDateTime = DateTime(
        _selectedDateTime.year,
        _selectedDateTime.month,
        _selectedDateTime.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    if (widget.existing != null) {
      final updated = widget.existing!.copyWith(
        title: title,
        scheduledAt: _selectedDateTime,
        notes: _notesController.text.trim(),
        category: _selectedCategory,
        amountLabel: _amountController.text.trim().isEmpty
            ? null
            : _amountController.text.trim(),
        clearAmountLabel: _amountController.text.trim().isEmpty,
      );
      await widget.controller.updateReminder(updated);
    } else if (widget.sourceNotificationId != null) {
      await widget.controller.confirmNotificationReminder(
        widget.sourceNotificationId!,
        customScheduledAt: _selectedDateTime,
        customTitle: title,
      );
    } else {
      await widget.controller.addReminder(
        title: title,
        scheduledAt: _selectedDateTime,
        notes: _notesController.text.trim(),
        category: _selectedCategory,
        amountLabel: _amountController.text.trim().isEmpty
            ? null
            : _amountController.text.trim(),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isEditing ? 'Edit Reminder' : 'New Reminder',
              style: AppTypography.screenHeading.copyWith(fontSize: 19),
            ),
            const SizedBox(height: 16),
            _SheetTextField(
              controller: _titleController,
              label: 'Title',
              hint: 'e.g., Workout at 6 PM',
              autofocus: !isEditing,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _PickerTile(
                    icon: Icons.calendar_today_outlined,
                    label: TimeFormatter.formatRelativeDay(_selectedDateTime),
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _PickerTile(
                    icon: Icons.access_time_rounded,
                    label: TimeFormatter.format12Hour(_selectedDateTime),
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Category', style: AppTypography.caption),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ReminderCategory.values.map((cat) {
                final selected = cat == _selectedCategory;
                return ChoiceChip(
                  label: Text(_categoryLabel(cat)),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                  selectedColor: AppColors.accentPeach,
                  backgroundColor: AppColors.surfaceElevated,
                  side: BorderSide(
                    color: selected
                        ? AppColors.accentPeach
                        : AppColors.borderSubtle,
                  ),
                  labelStyle: AppTypography.caption.copyWith(
                    color: selected
                        ? AppColors.textOnPeach
                        : AppColors.textBody,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            if (_selectedCategory == ReminderCategory.bill) ...[
              const SizedBox(height: 12),
              _SheetTextField(
                controller: _amountController,
                label: 'Amount (optional)',
                hint: 'e.g., \$74.50',
              ),
            ],
            const SizedBox(height: 12),
            _SheetTextField(
              controller: _notesController,
              label: 'Notes (optional)',
              hint: 'Add helpful context...',
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentPeach,
                foregroundColor: AppColors.textOnPeach,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                isEditing ? 'Save Changes' : 'Schedule Reminder',
                style: AppTypography.buttonPrimary.copyWith(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _categoryLabel(ReminderCategory category) {
    switch (category) {
      case ReminderCategory.study:
        return 'Study';
      case ReminderCategory.bill:
        return 'Bill';
      case ReminderCategory.fitness:
        return 'Fitness';
      case ReminderCategory.personal:
        return 'Personal';
    }
  }
}

class _SheetTextField extends StatelessWidget {
  const _SheetTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.caption),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          autofocus: autofocus,
          style: AppTypography.inputText,
          cursorColor: AppColors.accentPeach,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTypography.inputHint,
            filled: true,
            fillColor: AppColors.surfaceRecessed,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderSubtle),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.accentPeach),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceRecessed,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: AppColors.accentPeach),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.inputText,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
