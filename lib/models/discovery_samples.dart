import 'package:flutter/material.dart';

import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/models/discovery_request.dart';
import 'package:arsiv_app/models/discovery_result.dart';

/// "Bu içerikten keşfet" ekranları için örnek istek ve cevaplar (Hafta 7 ·
/// Ahmet). Ece'nin seçim ekranı ve Emir'in sonuç ekranı gerçek API'yi
/// beklemeden bunlarla hazırlanır ve test edilir. İçerik adları örnektir.
class DiscoverySamples {
  DiscoverySamples._();

  /// Kaynak: kütüphanede "Tamamlandı" olan bir savaş filmi.
  static const ContentItem warFilm = ContentItem(
    id: 'ornek_film_cephe',
    type: ContentType.film,
    title: 'Cephe Yolculuğu',
    year: 2024,
    rating: 7.8,
    genres: ['Savaş', 'Dram'],
    description: 'Örnek kaynak film.',
    meta: '2 sa 6 dk',
    artColors: [Color(0xFF6B4F2A), Color(0xFF1F1A12)],
  );

  /// Türü ortak tür tablosunda karşılığı olmayan bir kaynak.
  static const ContentItem unmappedFilm = ContentItem(
    id: 'ornek_film_belgesel',
    type: ContentType.film,
    title: 'Mavi Gezegen Notları',
    year: 2023,
    rating: 8.2,
    genres: ['Belgesel'],
    description: 'Örnek kaynak film (türü eşlenemez).',
    meta: '1 sa 32 dk',
    artColors: [Color(0xFF1E5A7A), Color(0xFF0B1E2A)],
  );

  static ContentItem _book(
    String id,
    String title,
    double rating,
    List<String> genres,
  ) => ContentItem(
    id: id,
    type: ContentType.book,
    title: title,
    year: 2019,
    rating: rating,
    genres: genres,
    description: 'Örnek kitap.',
    meta: '320 sayfa',
    artColors: const [Color(0xFF5FA8D3), Color(0xFF16324A)],
  );

  /// Film → Kitap isteği.
  static final DiscoveryRequest filmToBook = DiscoveryRequest(
    sourceItem: warFilm,
    targetType: ContentType.book,
  );

  /// Başarılı cevap: 3 kitap, her birinde ortak tür kanıtı.
  static DiscoveryResult success() => DiscoveryResult(
    request: filmToBook,
    status: DiscoveryStatus.success,
    sourceGenres: const ['Savaş', 'Dram'],
    matches: [
      DiscoveryMatch(
        item: _book('ornek_kitap_1', 'Siperdeki Mektuplar', 8.6, [
          'Savaş',
          'Dram',
        ]),
        matchedGenres: const ['Savaş', 'Dram'],
        score: 0.958,
      ),
      DiscoveryMatch(
        item: _book('ornek_kitap_2', 'Son Seferin Günlüğü', 8.0, ['Savaş']),
        matchedGenres: const ['Savaş'],
        score: 0.59,
      ),
      DiscoveryMatch(
        item: _book('ornek_kitap_3', 'Kırık Pusula', 0, ['Dram']),
        matchedGenres: const ['Dram'],
        score: 0.35,
      ),
    ],
  );

  /// Arama yapıldı ama uygun aday çıkmadı.
  static DiscoveryResult noMatch() => DiscoveryResult(
    request: filmToBook,
    status: DiscoveryStatus.noMatch,
    sourceGenres: const ['Savaş', 'Dram'],
  );

  /// Kaynağın türü eşlenemedi (arama yapılmadı).
  static DiscoveryResult genreNotFound() => DiscoveryResult(
    request: DiscoveryRequest(
      sourceItem: unmappedFilm,
      targetType: ContentType.book,
    ),
    status: DiscoveryStatus.genreNotFound,
  );

  /// Hedef servis cevap vermedi; "Tekrar dene" aynı isteği yeniler.
  static DiscoveryResult serviceError() => DiscoveryResult(
    request: filmToBook,
    status: DiscoveryStatus.serviceError,
    sourceGenres: const ['Savaş', 'Dram'],
    errorMessage: 'Google Books kotası doldu, biraz sonra tekrar dene.',
  );
}
