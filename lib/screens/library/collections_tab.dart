import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/user_collection.dart';
import 'package:arsiv_app/screens/library/collection_screen.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/library_store.dart';
import 'package:arsiv_app/widgets/collection_name_dialog.dart';
import 'package:arsiv_app/widgets/poster_art.dart';

/// Kütüphanem içindeki kişisel koleksiyonlar. Veri işlemleri CollectionStore'da.
class CollectionsTab extends StatelessWidget {
  const CollectionsTab({super.key});

  Future<void> _create(BuildContext context) async {
    final name = await showCollectionNameDialog(context);
    if (name == null || !context.mounted) return;
    CollectionStore.instance.create(name);
  }

  @override
  Widget build(BuildContext context) {
    final store = CollectionStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, LibraryStore.instance]),
      builder: (context, _) {
        final collections = store.collections;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () => _create(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Yeni koleksiyon'),
                  ),
                ),
              ),
            ),
            if (collections.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.collections_bookmark_outlined,
                            size: 48, color: AppColors.textSecondary),
                        SizedBox(height: 16),
                        Text('Henüz koleksiyonun yok.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(height: 8),
                        Text(
                          'Yeni koleksiyon oluşturarak film, kitap ve '
                          'oyunlarını bir araya getir.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 260,
                    mainAxisExtent: 230,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: collections.length,
                  itemBuilder: (_, i) => _CollectionCard(
                    collection: collections[i],
                    store: store,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({required this.collection, required this.store});

  final UserCollection collection;
  final CollectionStore store;

  @override
  Widget build(BuildContext context) {
    final items = store.itemsOf(collection).take(4).toList();
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CollectionScreen(collectionId: collection.id),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (var row = 0; row < 2; row++)
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var col = 0; col < 2; col++)
                            Expanded(
                              child: row * 2 + col < items.length
                                  ? PosterArt(
                                      item: items[row * 2 + col].item,
                                      borderRadius: 0,
                                    )
                                  : const ColoredBox(
                                      color: AppColors.cardHigh,
                                      child: Icon(
                                        Icons.collections_bookmark_outlined,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(collection.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('${collection.itemIds.length} içerik',
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
