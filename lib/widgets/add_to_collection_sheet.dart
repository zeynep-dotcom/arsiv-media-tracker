import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/user_collection.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/save_errors.dart';
import 'package:arsiv_app/widgets/collection_name_dialog.dart';

Future<void> showAddToCollectionSheet(
  BuildContext context,
  ContentItem item,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.card,
  showDragHandle: true,
  builder: (_) => AddToCollectionSheet(item: item),
);

/// İşaretleme anında kaydedilir; bir içerik birden fazla listede bulunabilir.
/// Kütüphaneye ekleme ve kalıcı kayıt CollectionStore'un sorumluluğundadır.
class AddToCollectionSheet extends StatefulWidget {
  const AddToCollectionSheet({super.key, required this.item});

  final ContentItem item;

  @override
  State<AddToCollectionSheet> createState() => _AddToCollectionSheetState();
}

class _AddToCollectionSheetState extends State<AddToCollectionSheet> {
  String? _error;

  Future<void> _create() async {
    final name = await showCollectionNameDialog(context);
    if (name == null || !mounted) return;
    CollectionStore.instance.create(name);
  }

  void _toggle(UserCollection collection, bool selected) {
    final store = CollectionStore.instance;
    var saved = true;
    if (selected) {
      saved = store.addItem(collection.id, widget.item);
    } else {
      store.removeItem(collection.id, widget.item.id);
    }
    setState(() => _error = saved ? null : SaveErrors.message);
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Koleksiyona ekle',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'Kapat',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(widget.item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textSecondary)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add),
                label: const Text('Yeni koleksiyon'),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Semantics(
                liveRegion: true,
                child: Text(_error!,
                    style: const TextStyle(color: AppColors.red)),
              ),
            ),
          Expanded(
            child: ListenableBuilder(
              listenable: CollectionStore.instance,
              builder: (context, _) {
                final collections = CollectionStore.instance.collections;
                return ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: collections.isEmpty ? 1 : collections.length,
                  itemBuilder: (_, index) {
                    if (collections.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Henüz koleksiyonun yok. Yeni koleksiyon '
                          'oluşturup bu içeriği ekleyebilirsin.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      );
                    }
                    final collection = collections[index];
                    return CheckboxListTile(
                      value: collection.contains(widget.item.id),
                      title: Text(collection.name),
                      subtitle: Text(
                        '${collection.itemIds.length} / '
                        '${UserCollection.maxItems} içerik',
                      ),
                      onChanged: (value) => _toggle(collection, value ?? false),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
  );
}
