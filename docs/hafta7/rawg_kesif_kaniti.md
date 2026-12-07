# Hafta 7 · Oyun hedefi (RAWG) · tür/etiket kanıtı

Sahibi: Enes · Tarih: 2026-12-07 · Dal: `dev/enes-hafta7`

"Bu içerikten keşfet" akışında hedef **Oyun** seçildiğinde (Film → Oyun, Kitap → Oyun)
adaylar RAWG'dan gelir. Bu belge üç demo türünün RAWG karşılığını ve canlı sorgu
sonucunu kayda geçirir. API anahtarı hiçbir sorguda gösterilmez (`key=***`).

## 1. Tür mü, etiket mi?

RAWG'da iki ayrı alan var: `genres` (19 sabit tür) ve `tags` (kullanıcı etiketleri).
Canlı kontrol `GET /api/genres`, `GET /api/tags/{slug}` ve `GET /api/genres/{slug}` ile yapıldı.

| Ortak tür | RAWG alanı | Değer | Kontrol sonucu |
|---|---|---|---|
| Savaş | `tags` | `war` | `/api/tags/war` → id 70, "War", ~10.100 oyun. `war` RAWG türleri arasında **yok**. |
| Bilim kurgu | `tags` | `sci-fi` | `/api/tags/sci-fi` → id 32, "Sci-fi", ~22.000 oyun. `sci-fi` RAWG türü **değil**. `science-fiction` etiketi yalnızca 2 oyunda var, kullanılmadı. |
| Macera | `genres` | `adventure` | `/api/genres/adventure` → id 3, ~152.000 oyun. `/api/tags/adventure` → "Not found". |

RAWG türlerinin tam listesi (2026-12-07): action, indie, adventure,
role-playing-games-rpg, strategy, shooter, casual, simulation, puzzle, arcade,
platformer, massively-multiplayer, racing, sports, fighting, family, board-games,
card, educational.

Bu karşılıklar `lib/core/config/genre_map.dart` içindeki `rawgParam` / `rawgValue`
sütunundadır. Savaş satırı bu hafta eklendi.

## 2. Tür kanıtı kuralı

- `getByGenre` doğru alanla sorgular (`tags=war`, `tags=sci-fi`, `genres=adventure`).
- Dönen her oyunun **kendi** `genres` / `tags` verisinde aranan değer olmalıdır.
  Değer varsa ortak etiket (ör. "Savaş") oyunun `genres` listesine eklenir.
- Değer yoksa oyun elenir. RAWG filtreyi yok sayıp genel liste döndürse bile
  sorgulanan tür oyuna kendiliğinden yazılmaz.
- Böylece motorun "Seçtiğin filmle ortak Savaş temasında" gerekçesi oyunun gerçek
  verisine dayanır.

## 3. Puan ölçeği

- RAWG `rating` alanı **0-5** ölçeğindedir. `rating_top` ölçeğin üst sınırı değil,
  en çok verilen oydur; canlı yanıtta 4 ya da 5 görülür.
- Ortak model 0-10 kullanır: `rating × 2`, sonuç 0-10 aralığında tutulur.
- Oy yoksa RAWG `0` döndürür. 0 "puan yok" demektir (`hasRating == false`) ve kartta
  puan gösterilmez. Eksik puanın sıralamadaki etkisi Ahmet'in kabul kriterlerindedir.
- Kapak (`background_image`) yoksa `imageUrl` boş kalır. Kart, oyun kimliğinden
  üretilen renkli görseli çizer.

## 4. Canlı sorgu sonucu (RawgService.getByGenre)

Komut (anahtar env.json'dan okunur, çıktıda görünmez):
`flutter test <geçici canlı test> --dart-define-from-file=env.json`

İstekler: `https://api.rawg.io/api/games?{tags|genres}=…&ordering=-added&page_size=20&page=1&key=***`

**Savaş** · `tags=war` · 20 oyun, 20'sinde "Savaş" var

| Kimlik | Oyun | Ortak modeldeki türler | Puan (0-10) | Kapak |
|---|---|---|---|---|
| rawg_4291 | Counter-Strike: Global Offensive | Nişancı, Savaş | 7.1 | var |
| rawg_3696 | Wolfenstein: The New Order | Nişancı, Aksiyon, Korku, Bilim kurgu, Savaş | 8.4 | var |
| rawg_4332 | Spec Ops: The Line | Nişancı, Aksiyon, Korku, Savaş | 8.2 | var |
| rawg_10243 | Company of Heroes 2 | Strateji, Savaş | 6.2 | var |
| rawg_362 | For Honor | Massively Multiplayer, Aksiyon, Fantastik, Savaş | 6.6 | var |

**Bilim kurgu** · `tags=sci-fi` · 20 oyun, 20'sinde "Bilim kurgu" var

| Kimlik | Oyun | Ortak modeldeki türler | Puan (0-10) | Kapak |
|---|---|---|---|---|
| rawg_4200 | Portal 2 | Nişancı, Bulmaca, Bilim kurgu, Komedi | 9.1 | var |
| rawg_13536 | Portal | Aksiyon, Bulmaca, Bilim kurgu, Komedi | 9.0 | var |
| rawg_13537 | Half-Life 2 | Nişancı, Aksiyon, Korku, Bilim kurgu | 8.9 | var |
| rawg_4062 | BioShock Infinite | Nişancı, Aksiyon, Bilim kurgu, Fantastik | 8.8 | var |
| rawg_802 | Borderlands 2 | Nişancı, Aksiyon, Bilim kurgu, Komedi | 8.0 | var |

**Macera** · `genres=adventure` · 20 oyun, 20'sinde "Macera" var

| Kimlik | Oyun | Ortak modeldeki türler | Puan (0-10) | Kapak |
|---|---|---|---|---|
| rawg_3439 | Life is Strange | Macera, Gizem | 8.2 | var |
| rawg_1030 | Limbo | Macera, Aksiyon, Korku | 8.3 | var |
| rawg_4459 | Grand Theft Auto IV | Macera, Aksiyon, Komedi | 8.5 | var |
| rawg_41 | Little Nightmares | Platform, Macera, Korku, Aksiyon | 8.1 | var |
| rawg_23027 | The Walking Dead: Season 1 | Macera, Aksiyon, Korku, Dram | 8.7 | var |

Canlı sonuçlar zamanla değişebilir. Aynı oyunların her seferinde gelmesi beklenmez;
beklenen, her oyunun aranan türü kendi verisinde taşımasıdır.

## 5. Sabit testler

`test/rawg_discovery_test.dart` gerçek servis ya da anahtar istemez. Kapsadıkları:

- Tür/etiket eşlemesi: Savaş ve Bilim kurgu `tags`, Macera `genres`; Savaş Türkçe ve İngilizce adla bulunur.
- Doğru sorgu parametresi: tür yerine etiketle, etiket yerine türle aranmaz.
- Tür kanıtı: etiketi olmayan oyun elenir, sorgulanan tür oyuna eklenmez, üçüncü sıradaki RAWG türü kaybolmaz.
- Dönüşüm: `rawg_` kimliği, oyun türü, yıl, 0-5 → 0-10 puan, puan yok (null ve 0), kapak yok.
- Boş liste, `results` alanı olmayan cevap, 401, 429 ve anahtar yokken istek atılmaması.
- Servis düzeyinde Film → Oyun (Savaş), Kitap → Oyun (Bilim kurgu), Macera kaynağı; ortak tabloda olmayan tür atlanır.

## 6. Diğer ekiplerle bağlantı

- **Ahmet (recommendFrom):** Oyun adayının `genres` listesindeki ortak etiketler kanıtlıdır, `matchedGenres` doğrudan buradan hesaplanabilir.
- **Emir (sonuç ekranı):** Oyun hedefinde `RawgService.attribution` kaynak notu gösterilmelidir. Detay için mevcut `getDetails` kullanılır, kimlik `rawg_<id>` olarak korunur.
- **Ali Kağan / Abdulkadir:** Savaş satırındaki `tmdbId: 10752` ve `booksSubject: 'war'` değerleri kendi sütunlarınızdır; doğrulayıp gerekirse düzeltin.
