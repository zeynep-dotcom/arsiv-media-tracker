# Hafta 7 · Film hedefi (TMDB) · tür eşleme ve dönüşüm kanıtı

Sahibi: Ali Kağan · Tarih: 2026-12-07 · Dal: `dev/alikagan-hafta7`

"Bu içerikten keşfet" akışında hedef **Film** seçildiğinde (Kitap → Film, Oyun → Film)
adaylar TMDB'den (`/3/discover/movie`) gelir. Bu belge üç demo türünün TMDB v3 film
karşılıklarını, tür kanıtı kuralını, puan/kimlik davranışını ve sabit test kapsamını
kayda geçirir. API anahtarı hiçbir sorguda gösterilmez (`Authorization: Bearer ***` /
`api_key=***`).

## 1. TMDB film tür karşılıkları (Savaş, Bilim kurgu, Macera)

TMDB v3 `/3/genre/movie/list?language=tr-TR` sabit film tür kimlikleri:

| Ortak tür | TMDB `tmdbId` | `TmdbService.genreNames` | `GenreMap` durumu |
|---|---|---|---|
| Savaş | `10752` | `10752: 'Savaş'` | Enes'in `#39` PR'ındaki `tmdbId: 10752` değeri TMDB v3 film türüyle birebir doğrudur. |
| Bilim kurgu | `878` | `878: 'Bilim kurgu'` | `lib/core/config/genre_map.dart` içinde doğrulandı (`tmdbId: 878`). |
| Macera | `12` | `12: 'Macera'` | `lib/core/config/genre_map.dart` içinde doğrulandı (`tmdbId: 12`). |

*(Çakışma olmaması için `GenreMap` içindeki Savaş satırı Enes'in `#39` PR'ında tek
yerden eklenmektedir; `tmdbId: 10752` karşılığı TMDB sütunu olarak doğrulandı.)*

## 2. Tür kanıtı ve üçüncü türün korunması

- `TmdbService.getByGenre(genre)` isteği şu biçimde gönderir:
  `GET https://api.themoviedb.org/3/discover/movie?with_genres={tmdbId}&sort_by=popularity.desc&language=tr-TR&include_adult=false&page=1`
- Dönen her filmin **kendi** `genre_ids` listesinde `genre.tmdbId` bulunmalıdır.
  Bulunmayan filmler listeden çıkarılır; genel liste dönse bile sorgulanan tür filme
  koşulsuz eklenmez.
- `TmdbService.mapGenres`: Kartta gösterilen ilk iki türün ardına, filmin kendi
  `genre_ids` (veya `getDetails` içindeki `genres`) verisinde bulunan diğer ortak
  `GenreMap` türleri (ör. 3. sıradaki `Savaş`, `Bilim kurgu`, `Macera`) eklenir.
  Böylece hem **aday filmler** hem de kütüphaneden seçilen **kaynak filmler** ortak
  tür kanıtını kaybetmez.

## 3. Puan ölçeği ve kimlik ayrımı

- **Puan (`0–10`):** TMDB `vote_average` alanı zaten 0–10 ölçeğindedir.
  `TmdbService.ratingOutOf10` eksik (`null`), `NaN` veya `<= 0` değerleri `0` yapar
  (`ContentItem.hasRating == false`), üst sınırı `10.0` ile sınırlar.
- **Kimlik ayrımı:** Film kayıtları mevcut `tmdb_<id>` biçimini korur; dizi kayıtları
  (`tmdb_tv_<id>`) ile çakışmaz. `TmdbService.movieIdFrom` yalnızca `tmdb_<id>` film
  kimliklerini kabul eder ve `tmdb_tv_<id>` kayıtları için `/3/movie/...` isteği atmaz.
- **Afiş/arka plan eksikliği:** `poster_path` veya `backdrop_path` boş ya da `null`
  olduğunda `imageUrl` / `backdropUrl` `null` döner ve kart yedek renk görselini çizer.

## 4. Sabit testler (`test/tmdb_discovery_test.dart`)

Gerçek anahtar olmadan çalışan sabit test kapsamı:

- Üç demo türünün (`Savaş: 10752`, `Bilim kurgu: 878`, `Macera: 12`) eşlemesi ve
  `/3/discover/movie?with_genres=...` sorgu doğrulaması.
- Tür kanıtı: `genre_ids` içinde aranan `tmdbId` olmayan filmlerin elenmesi; 3. sıradaki
  ortak türün (`[18, 28, 10752]`) hem adayda hem `getDetails` kaynak filmde korunması.
- Film (`tmdb_<id>`) ve dizi (`tmdb_tv_<id>`) kimlik ayrımı.
- Eksik/sıfır/NaN/taşan puan (`ratingOutOf10`), boş afiş/arka plan, boş liste,
  `results` alanı olmayan cevap, `401`/`429` HTTP hataları ve anahtarsız istek engeli.
- Servis düzeyinde **Kitap → Film** ve **Oyun → Film** aday seçimi, `getDetails` ve
  `LibraryStore.add` doğrulaması.

## 5. Canlı TMDB doğrulama komutu (anahtarsız çıktı)

Yerel `env.json` (`TMDB_TOKEN`) bulunan cihazda üç demo türü tek komutla doğrulanabilir:

```bash
flutter run --dart-define-from-file=env.json
```

Canlı sorgular yalnızca şu uç noktaları kullanır (anahtar başlıkta/sorguda gizlenir):
- Savaş: `https://api.themoviedb.org/3/discover/movie?with_genres=10752&sort_by=popularity.desc&language=tr-TR&include_adult=false&page=1`
- Bilim kurgu: `https://api.themoviedb.org/3/discover/movie?with_genres=878&sort_by=popularity.desc&language=tr-TR&include_adult=false&page=1`
- Macera: `https://api.themoviedb.org/3/discover/movie?with_genres=12&sort_by=popularity.desc&language=tr-TR&include_adult=false&page=1`
