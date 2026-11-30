import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/widgets/collection_name_dialog.dart';
import 'package:arsiv_app/widgets/content_card.dart';
import 'package:arsiv_app/widgets/poster_art.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, required this.collectionId});

  final String collectionId;

  Future<void> _rename(BuildContext context, String currentName) async {
    final name = await showCollectionNameDialog(
      context, initialName: currentName,
    );
    if (name == null || !context.mounted) return;
    CollectionStore.instance.rename(collectionId, name);
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        title: const Text('Koleksiyon silinsin mi?'),
        content: const Text(
          'Koleksiyon silinecek. İçerikleri kütüphanende kalacak.',
        ),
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
    if (confirmed != true || !context.mounted) return;
    CollectionStore.instance.delete(collectionId);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = CollectionStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, LibraryStore.instance]),
      builder: (context, _) {
        final collection = store.byId(collectionId);
        final entries = collection == null
            ? const <LibraryEntry>[]
            : store.itemsOf(collection);
        return Scaffold(
          appBar: AppBar(
            title: Text(collection?.name ?? 'Koleksiyon'),
            actions: [
              if (collection != null)
                PopupMenuButton<String>(
                  tooltip: 'Koleksiyon işlemleri',
                  onSelected: (value) {
                    if (value == 'rename') {
                      _rename(context, collection.name);
                    } else if (value == 'delete') {
                      _delete(context);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                    PopupMenuItem(value: 'delete', child: Text('Koleksiyonu sil')),
                  ],
                ),
            ],
          ),
          body: collection == null
              ? const Center(child: Text('Bu koleksiyon artık yok.'))
              : entries.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'Bu koleksiyon boş.\nBir içeriğin Detay ekranındaki '
                          '“Koleksiyona ekle” butonuyla içerik ekleyebilirsin.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = entries[index].item;
                        return Dismissible(
                          key: ValueKey(item.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppColors.redDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.remove_circle_outline),
                          ),
                          onDismissed: (_) => store.removeItem(
                            collectionId, item.id,
                          ),
                          child: Material(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(12),
                            child: ListTile(
                              contentPadding: const EdgeInsets.all(10),
                              leading: SizedBox(
                                width: 44,
                                height: 64,
                                child: PosterArt(item: item, borderRadius: 6),
                              ),
                              title: Text(item.title),
                              subtitle: Text(item.type.label),
                              trailing: IconButton(
                                tooltip: 'Koleksiyondan çıkar',
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => store.removeItem(
                                  collectionId, item.id,
                                ),
                              ),
                              onTap: () => openDetail(context, item),
                            ),
                          ),
                        );
                      },
                    ),
        );
      },
    );
  }
}
