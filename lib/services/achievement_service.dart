import 'package:flutter/material.dart';

import 'package:arsiv_app/models/achievement.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/library_entry.dart';
import 'package:arsiv_app/services/collection_store.dart';
import 'package:arsiv_app/services/library_store.dart';

/// Rozetler (Hafta 8 · Abdulkadir): kullanıcının kendi kayıtlarından
/// telefonda hesaplanır, yeni Firestore okuması yapılmaz.
class AchievementService {
  AchievementService._();

  /// Mevcut kullanıcının rozetleri.
  /// [goalsReached]: ulaşılan yıllık hedef sayısı (Akif'in hedef servisi
  /// main'e girince buraya bağlanacak; şimdilik 0).
  static List<Achievement> current({int goalsReached = 0}) => compute(
        library: LibraryStore.instance.entries,
        collectionCount: CollectionStore.instance.collections.length,
        goalsReached: goalsReached,
      );

  /// Açılmış rozet sayısı (Enes'in yıllık özet kartı için).
  static int unlockedCount(List<Achievement> achievements) =>
      achievements.where((a) => a.unlocked).length;

  /// Rozetleri verilen kayıtlardan hesaplar. Saf fonksiyon: aynı girdi her
  /// zaman aynı sonucu verir, testte doğrudan kullanılır.
  static List<Achievement> compute({
    required Iterable<LibraryEntry> library,
    int collectionCount = 0,
    int goalsReached = 0,
  }) {
    final done =
        library.where((e) => e.status == LibraryStatus.done).toList();
    int doneOf(ContentType type) =>
        done.where((e) => e.item.type == type).length;

    const worlds = [ContentType.film, ContentType.book, ContentType.game];
    final worldsVisited = worlds.where((t) => doneOf(t) > 0).length;

    final perMonth = <String, int>{};
    for (final e in done) {
      final d = e.completedAt;
      if (d == null) continue;
      final key = '${d.year}-${d.month}';
      perMonth[key] = (perMonth[key] ?? 0) + 1;
    }
    final bestMonth =
        perMonth.values.fold<int>(0, (best, n) => n > best ? n : best);

    return [
      Achievement(
        id: 'ilk-adim',
        title: 'İlk Adım',
        description: 'İlk içeriğini tamamla.',
        target: 1,
        progress: done.length,
        unit: 'içerik',
        icon: Icons.flag_outlined,
      ),
      Achievement(
        id: 'kitap-kurdu',
        title: 'Kitap Kurdu',
        description: '10 kitabı tamamla.',
        target: 10,
        progress: doneOf(ContentType.book),
        unit: 'kitap',
        icon: Icons.menu_book_outlined,
      ),
      Achievement(
        id: 'sinefil',
        title: 'Sinefil',
        description: '25 filmi tamamla.',
        target: 25,
        progress: doneOf(ContentType.film),
        unit: 'film',
        icon: Icons.movie_outlined,
      ),
      Achievement(
        id: 'oyuncu-ruhu',
        title: 'Oyuncu Ruhu',
        description: '10 oyunu tamamla.',
        target: 10,
        progress: doneOf(ContentType.game),
        unit: 'oyun',
        icon: Icons.sports_esports_outlined,
      ),
      Achievement(
        id: 'uc-dunyanin-gezgini',
        title: 'Üç Dünyanın Gezgini',
        description: 'Film, kitap ve oyundan en az birer içerik tamamla.',
        target: 3,
        progress: worldsVisited,
        unit: 'alan',
        icon: Icons.public,
      ),
      Achievement(
        id: 'elestirmen',
        title: 'Eleştirmen',
        description: '20 içeriğe puan ver.',
        target: 20,
        progress: library.where((e) => e.userRating != null).length,
        unit: 'puan',
        icon: Icons.star_outline,
      ),
      Achievement(
        id: 'koleksiyoncu',
        title: 'Koleksiyoncu',
        description: '3 koleksiyon oluştur.',
        target: 3,
        progress: collectionCount,
        unit: 'koleksiyon',
        icon: Icons.collections_bookmark_outlined,
      ),
      Achievement(
        id: 'hedef-avcisi',
        title: 'Hedef Avcısı',
        description: 'Bir yıllık hedefine ulaş.',
        target: 1,
        progress: goalsReached,
        unit: 'hedef',
        icon: Icons.emoji_events_outlined,
      ),
      Achievement(
        id: 'maraton',
        title: 'Maraton',
        description: 'Bir ay içinde 5 içerik tamamla.',
        target: 5,
        progress: bestMonth,
        unit: 'içerik',
        icon: Icons.bolt_outlined,
      ),
      Achievement(
        id: 'tutkun',
        title: 'Tutkun',
        description: '5 içeriği favorilerine ekle.',
        target: 5,
        progress: library.where((e) => e.favorite).length,
        unit: 'favori',
        icon: Icons.favorite_border,
      ),
      Achievement(
        id: 'arsivci',
        title: 'Arşivci',
        description: 'Kütüphanende 50 içerik biriktir.',
        target: 50,
        progress: library.length,
        unit: 'içerik',
        icon: Icons.inventory_2_outlined,
      ),
    ];
  }
}