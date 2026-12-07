# "Bu içerikten keşfet" sözleşmesi

**Hazırlayan:** Ahmet · **Hafta 7** · Ekranlar (Ece, Emir), API servisleri (Ali Kağan, Abdulkadir, Enes) ve
kullanıcı verisi (Akif) bu sözleşmeye göre birbirine bağlanır.

## 1. Akış

```text
Ece: kaynak + hedef seçimi
   └─ DiscoveryRequest(sourceItem, targetType)
        └─ RecommendationService.recommendFrom(istek, libraryIds: ..., hiddenIds: ...)
             └─ AppServices.forType(hedef).getByGenre(tür)   ← kaynağın her türü için
        └─ DiscoveryResult(status, matches, sourceGenres, errorMessage)
Emir: sonuç ekranı (başlık, en fazla 6 kart, "Neden önerildi?")
```

## 2. İstek: `DiscoveryRequest` (`lib/models/discovery_request.dart`)

| Alan | Açıklama |
|---|---|
| `sourceItem` | Kullanıcının seçtiği, kütüphanesinde **Tamamlandı** olan `ContentItem` (Akif'in `completedSources` listesinden). |
| `targetType` | Öneri istenen alan: `film`, `book` ya da `game`. |

- Geçerli hedefler: `DiscoveryRequest.targetsFor(kaynak.type)`. Film → Kitap/Oyun, Kitap → Film/Oyun, Oyun → Film/Kitap.
- Kaynakla aynı alan ya da dizi seçilirse istek **kurulamaz** (`ArgumentError`). Ece'nin ekranı yalnızca `targetsFor` sonucunu gösterir.
- İki istek, kaynak kimliği ve hedef aynıysa eşittir (`==`).

## 3. Cevap: `DiscoveryResult` (`lib/models/discovery_result.dart`)

| Alan | Açıklama |
|---|---|
| `request` | Cevabın ait olduğu istek. |
| `status` | `success`, `genreNotFound`, `noMatch`, `serviceError` (aşağıda). |
| `matches` | En fazla 6 `DiscoveryMatch`, iyiden kötüye. Yalnızca `success`'te dolu. |
| `matches[i].item` | Önerilen `ContentItem` (hedef alandan). Detay ve "Kütüphaneme Ekle" bununla çalışır. |
| `matches[i].matchedGenres` | Kaynakla **doğrulanmış** ortak türler, GenreMap etiketleriyle ("Savaş"). Boş olamaz. |
| `matches[i].score` | 0-1 arası sıralama puanı. |
| `sourceGenres` | Kaynağın aramada kullanılan türleri. |
| `errorMessage` | `serviceError`'da servisin mesajı. |

Hazır metinler (Emir isterse kullanır):
- `result.headline` → "Cephe Yolculuğu filminden kitap önerileri"
- `result.route` → "Film → Kitap"
- `result.explanationFor(match)` → "Seçtiğin “Cephe Yolculuğu” filmiyle ortak Savaş temasında."

### Durumlar ve ekranda gösterilecekler

| `status` | Ne zaman | Önerilen mesaj ve düğme |
|---|---|---|
| `success` | En az bir öneri var | Kartlar |
| `genreNotFound` | Kaynağın hiçbir türü ortak tür tablosunda yok; arama yapılmadı | "Bu içeriğin türüyle eşleşen bir tema bulamadık." + **Seçimi değiştir** |
| `noMatch` | Arama yapıldı, ortak türü kanıtlı ve kütüphanede olmayan aday yok | "Bu seçim için uygun eşleşme yok." + **Seçimi değiştir** |
| `serviceError` | Hedef servisin bütün istekleri hata verdi | "Öneriler yüklenemedi." + **Tekrar dene** (aynı istek) |

### Eski cevap

Kullanıcı bu arada kaynağı ya da hedefi değiştirdiyse gelen cevap gösterilmez:
`if (result.request != güncelİstek) return;`. Hesap değişince istek de sonuç da temizlenir.

## 4. Motorun kuralları (`RecommendationService.recommendFrom`)

1. **Yalnızca seçilen kaynak:** Kaynağın kendi türleri kullanılır. Kullanıcının tür tercihleri, diğer kütüphane kayıtları ve kullanıcının kaynağa verdiği puan gerekçeye karışmaz; düşük puanlı bir kaynak da seçilebilir. "Sevdiğin için" denmez.
2. **Kaynağın türleri:** `ContentItem.genres` ortak tür tablosuna (GenreMap) çevrilir. Etiket, takma ad (İngilizce dahil), Google Books konusu ya da RAWG değeriyle eşleşen türler sayılır ("Science Fiction" → "Bilim kurgu").
3. **Adaylar:** Hedef servisten, kaynağın her türü için `getByGenre(tür)` ile, 1. sayfa.
4. **Tür kanıtı:** Aday ancak **kendi** `genres` listesinde kaynakla ortak bir tür varsa kabul edilir. Motor sorgulanan türü adaya eklemez.
5. **Eleme:** Kütüphanedeki her durumdaki kayıt (`libraryIds`), gizlenen kimlikler (`hiddenIds`, şu an kullanılmıyor), kaynağın kendisi, hedef alandan olmayanlar ve tekrarlar. Kimlikler sağlayıcı önekleriyle karşılaştırılır (film ve oyunun aynı sayısal kimliği karışmaz).
6. **Puan:** `0,7 × (ortak tür sayısı / kaynağın tür sayısı) + 0,3 × API puanı / 10`. API puanı 0-10 ölçeğindedir (servisler çevirir).
7. **Eksik puan:** API puanı yoksa (`rating == 0`) puanın %30'luk kısmı 0 sayılır. Aday elenmez, yalnızca geride kalır.
8. **Eşitlik sırası:** puan → ortak tür sayısı → API puanı → ad (Türkçe karakterden bağımsız, A→Z) → kimlik. Aynı girdi her zaman aynı sırayı verir.
9. **En fazla 6 öneri.**
10. **Hata:** Bir türün isteği hata verirse diğer türlerle devam edilir; hepsi hata verirse `serviceError`.
11. Keşfet'teki "Bu haftanın önerisi" ve onun kuralları değişmedi.

## 5. API servisleri için tür kanıtı kuralı (Ali Kağan, Abdulkadir, Enes)

- `getByGenre(tür)` sonucundaki her içerikte, o tür **gerçekten doğrulandıysa** `genres` listesinde GenreMap etiketi ("Savaş") ya da takma adlarından biri ("war") bulunmalı.
- Doğrulama sağlayıcının kendi verisinden (TMDB `genre_ids`, Google Books `categories`, RAWG `genres`/`tags`) ya da canlı denemeyle doğrulanmış bir sağlayıcı filtresinden gelir. Genel liste dönerse sorgulanan tür her içeriğe koşulsuz eklenmez; kanıtı olmayan içerik ya listeden çıkarılır ya da türü eklenmeden bırakılır (motor onu zaten eler).
- Puan ortak modele 0-10 olarak yazılır; puan yoksa `0`.
- Demo türleri: **Savaş**, **Bilim kurgu**, **Macera**. Savaş satırı Enes'in PR'ında (#39) ekleniyor; TMDB (10752) ve Google Books (`war`) sütunları ilgili sahiplerce doğrulanacak.

## 6. Örnekler

Ece ve Emir ekranları `lib/models/discovery_samples.dart` ile, gerçek API'yi beklemeden kurabilir:

```dart
import 'package:arsiv_app/models/discovery_samples.dart';

DiscoverySamples.filmToBook;      // istek: Cephe Yolculuğu (Film) → Kitap
DiscoverySamples.success();       // 3 kitap, ortak tür kanıtıyla
DiscoverySamples.noMatch();       // uygun eşleşme yok
DiscoverySamples.genreNotFound(); // kaynağın türü eşlenemedi
DiscoverySamples.serviceError();  // servis hatası
```

Başarılı örnekteki ilk kart:

```text
item:          Siperdeki Mektuplar (Kitap, API puanı 8,6)
matchedGenres: [Savaş, Dram]
score:         0,958 = 0,7 × 2/2 + 0,3 × 0,86
gerekçe:       Seçtiğin “Cephe Yolculuğu” filmiyle ortak Savaş ve Dram temalarında.
```
