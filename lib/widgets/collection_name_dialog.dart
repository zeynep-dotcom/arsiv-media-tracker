import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/user_collection.dart';

/// Oluşturma ve yeniden adlandırmada aynı doğrulama kullanılır.
Future<String?> showCollectionNameDialog(
  BuildContext context, {
  String? initialName,
}) => showDialog<String>(
  context: context,
  builder: (_) => _CollectionNameDialog(initialName: initialName),
);

class _CollectionNameDialog extends StatefulWidget {
  const _CollectionNameDialog({this.initialName});

  final String? initialName;

  @override
  State<_CollectionNameDialog> createState() => _CollectionNameDialogState();
}

class _CollectionNameDialogState extends State<_CollectionNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.of(context).pop(_name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.card,
    title: Text(widget.initialName == null
        ? 'Yeni koleksiyon'
        : 'Koleksiyonu yeniden adlandır'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: TextFormField(
          controller: _name,
          autofocus: true,
          maxLength: UserCollection.maxNameLength,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Koleksiyon adı',
            hintText: 'Örn. Yaz tatili',
            errorMaxLines: 2,
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            final name = value?.trim() ?? '';
            if (name.isEmpty) return 'Koleksiyon adı boş olamaz.';
            if (name.runes.length > UserCollection.maxNameLength) {
              return 'Koleksiyon adı en fazla 40 karakter olabilir.';
            }
            return null;
          },
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(widget.initialName == null ? 'Oluştur' : 'Kaydet'),
      ),
    ],
  );
}
