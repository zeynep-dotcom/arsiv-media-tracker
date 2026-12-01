import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/services/save_errors.dart';

/// Detay ekranının kişisel not arayüzü; yalnızca kütüphanede görünür.
/// Üst ekran NoteStore.get sonucunu [text]/[hasSpoiler] ile verir ve
/// NoteStore.save/delete çağrılarını callback'lere bağlar. Veri saklanmaz.
class NoteSection extends StatefulWidget {
  const NoteSection({
    super.key,
    required this.itemId,
    required this.inLibrary,
    this.text,
    this.hasSpoiler = false,
    required this.onSave,
    required this.onDelete,
  });

  final String itemId;
  final bool inLibrary;
  final String? text;
  final bool hasSpoiler;
  final Future<void> Function(String text, bool hasSpoiler) onSave;
  final Future<void> Function() onDelete;

  @override
  State<NoteSection> createState() => _NoteSectionState();
}

class _NoteSectionState extends State<NoteSection> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();
  bool _editing = false;
  bool _draftSpoiler = false;
  bool _revealed = false;
  bool _busy = false;
  bool _confirming = false;
  String? _error;
  int _generation = 0;

  bool get _hasNote => widget.text?.trim().isNotEmpty ?? false;

  @override
  void didUpdateWidget(covariant NoteSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId ||
        oldWidget.inLibrary != widget.inLibrary) {
      _generation++;
      _editing = false;
      _busy = false;
      _confirming = false;
      _revealed = false;
      _error = null;
      _controller.clear();
    } else if (oldWidget.text != widget.text ||
        oldWidget.hasSpoiler != widget.hasSpoiler) {
      _revealed = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _edit() {
    _controller.text = widget.text ?? '';
    setState(() {
      _draftSpoiler = widget.hasSpoiler;
      _editing = true;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final generation = _generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(_controller.text.trim(), _draftSpoiler);
      if (mounted && generation == _generation) {
        setState(() {
          _editing = false;
          _revealed = false;
        });
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = SaveErrors.message);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete() async {
    if (_busy || _confirming) return;
    final generation = _generation;
    setState(() => _confirming = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text('Not silinsin mi?'),
        content: const Text('Bu not silinecek. Bu işlem geri alınamaz.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (!mounted || generation != _generation) return;
    setState(() => _confirming = false);
    if (confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDelete();
      if (mounted && generation == _generation) {
        setState(() => _revealed = false);
      }
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _error = SaveErrors.message);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.inLibrary) return const SizedBox.shrink();
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.edit_note, color: AppColors.textSecondary),
                SizedBox(width: 8),
                Text(
                  'Notum',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_editing)
              _editor()
            else if (_hasNote) ...[
              _note(),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _busy || _confirming ? null : _edit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Düzenle'),
                  ),
                  TextButton.icon(
                    onPressed: _busy || _confirming ? null : _delete,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Notu sil'),
                  ),
                ],
              ),
            ] else ...[
              const Text(
                'Aklında kalanları kendine not et.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Not ekle'),
                ),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(semanticsLabel: 'İşlem sürüyor'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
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
    );
  }

  Widget _editor() => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _controller,
          enabled: !_busy,
          minLines: 3,
          maxLines: 8,
          maxLength: 1000,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          buildCounter: (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => Text('${_controller.text.runes.length} / 1000'),
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Kişisel notun',
            hintText: 'Bu içerik hakkında ne düşünüyorsun?',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return 'Bir not yaz.';
            if (value.runes.length > 1000) {
              return 'Not en fazla 1000 karakter olabilir.';
            }
            return null;
          },
        ),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Spoiler içeriyor'),
          value: _draftSpoiler,
          onChanged: _busy
              ? null
              : (value) => setState(() => _draftSpoiler = value),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _editing = false;
                      _error = null;
                      _controller.clear();
                    }),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _note() {
    final hidden = widget.hasSpoiler && !_revealed;
    final text = Text(widget.text!, style: const TextStyle(height: 1.5));
    if (!hidden) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text,
          if (widget.hasSpoiler)
            TextButton.icon(
              onPressed: () => setState(() => _revealed = false),
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('Spoileri gizle'),
            ),
        ],
      );
    }
    return Semantics(
      button: true,
      label: 'Spoiler içeriyor. Notu göster.',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _revealed = true),
        child: ExcludeSemantics(
          child: Stack(
            alignment: Alignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 80),
                child: ClipRect(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                    child: text,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.visibility_off_outlined),
                    SizedBox(height: 4),
                    Text('Spoiler içeriyor', textAlign: TextAlign.center),
                    Text('Görmek için dokun', textAlign: TextAlign.center),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
