import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/services/save_errors.dart';

/// Kaydetme işlemini çağıran ekran sağlar; diyalog veri saklamaz.
Future<bool?> showGoalDialog(
  BuildContext context, {
  required int year,
  ContentType initialType = ContentType.book,
  int? initialTarget,
  required Future<void> Function(ContentType type, int target) onSave,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => GoalDialog(
    year: year,
    initialType: initialType,
    initialTarget: initialTarget,
    onSave: onSave,
  ),
);

/// Hafta 5: kitap, film veya oyun için yıllık hedef oluşturma/düzenleme.
/// Akif'in GoalStore.set metodu [onSave] üzerinden bağlanacak.
class GoalDialog extends StatefulWidget {
  const GoalDialog({
    super.key,
    required this.year,
    this.initialType = ContentType.book,
    this.initialTarget,
    required this.onSave,
  });

  final int year;
  final ContentType initialType;
  final int? initialTarget;
  final Future<void> Function(ContentType type, int target) onSave;

  @override
  State<GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<GoalDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _target = TextEditingController(
    text: widget.initialTarget?.toString() ?? '',
  );
  late ContentType _type = widget.initialType;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_type, int.parse(_target.text.trim()));
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _error = SaveErrors.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      backgroundColor: AppColors.card,
      title: Text(
        widget.initialTarget == null
            ? '${widget.year} hedefim'
            : '${widget.year} hedefimi düzenle',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bu yıl ne kadarını tamamlamak istersin?',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final type in ContentType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: _type == type,
                      selectedColor: AppColors.forType(type),
                      labelStyle: const TextStyle(color: Colors.white),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _type = type),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _target,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: const InputDecoration(
                  labelText: 'Hedef sayısı',
                  hintText: 'Örn. 20',
                  helperText: '1 ile 500 arasında bir sayı gir.',
                  helperMaxLines: 2,
                  errorMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final target = int.tryParse(value?.trim() ?? '');
                  return target == null || target < 1 || target > 500
                      ? '1 ile 500 arasında tam sayı gir.'
                      : null;
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.red),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Kaydet'),
        ),
      ],
    ),
  );
}
