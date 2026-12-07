# Hafta 8 · "2026 Özetim" hesapları (WrappedService)

Sahibi: Enes · Dal: `dev/enes-hafta8` · Ekran: Emir (`wrapped_screen.dart`)

Özetin sayıları `lib/services/wrapped_service.dart` içinde saf Dart'la hesaplanır.

- Firestore'a ek okuma yapılmaz; veri LibraryStore'daki kayıtlardan gelir.
- Yıl süzgeci ve tür sayımı İstatistik'in `StatsService`'i ile yapılır. Böylece İstatistik ekranı ve özet aynı kuralla sayar.

## Kullanım (Emir için)

```dart
final summary = WrappedService.compute(
  LibraryStore.instance.entries,   // mevcut hesabın kayıtları
  year: 2026,
  badgeCount: achievements.where((a) => a.unlocked).length, // Abdulkadir
);
if (!summary.hasEnoughData) {
  // "Özetin için birkaç içerik daha tamamla" (3'ten az tamamlanan)
}
```

- Yıl seçici için `WrappedService.availableYears(entries)` kullanılır. İçerik tamamlanmış yılları yeniden eskiye döndürür.
- Ekranı gerçek veri olmadan çizmek için `WrappedSummary.sample()` hazır.

## Alanlar

| Alan | Anlamı |
|---|---|
| `year` | Özetin yılı |
| `totalCompleted` | Yıl içinde tamamlanan sayısı |
| `byType` | Alanlara göre tamamlanan (Film/Kitap/Oyun; her alan bulunur) |
| `topGenre`, `topGenreCount` | En sık geçen tür ve kaç içerikte geçtiği |
| `topRated` | En yüksek kullanıcı puanlı kayıt (`LibraryEntry`) |
| `busiestMonth`, `busiestMonthName`, `busiestMonthCount` | En yoğun ay (1-12, "Mart") ve o aydaki sayı |
| `monthly` | Ocak-Aralık tamamlanan sayıları (12 eleman) |
| `totalHours`, `hoursByType` | Film + dizi + oyun toplam saat ve alanlara göre dağılımı |
| `pagesRead` | Tamamlanan kitapların toplam sayfası |
| `unknownLengthCount` | Süresi/sayfası bilinmediği için toplama katılmayan sayısı |
| `badgeCount` | Açılmış rozet sayısı (rozet servisinden gelir) |
| `showsGameSource`, `gameSourceNote` | Oyun varsa RAWG kaynak notu gösterilir |

## Kurallar

- **Hangi kayıtlar sayılır?**
  - Durumu **Tamamlandı** olan ve tamamlanma tarihi seçilen yılda olan kayıtlar.
  - Tamamlanma tarihi olmayan eski kayıtlarda eklenme tarihi kullanılır; İstatistik ile aynı kural.
  - Devam eden, planlanan ve yarım kalan kayıtlar hiçbir alana girmez.
- **En sevilen tür:**
  - En sık geçen tür seçilir.
  - Eşitlikte ada göre alfabetik ilk tür seçilir; İstatistik ekranıyla aynı sıra.
  - "Film", "Kitap", "Oyun" gibi alan adları tür sayılmaz. Bunlar türü bilinmeyen kayıtların yer tutucusudur.
- **En iyi içerik:**
  - En yüksek kullanıcı puanlı kayıt seçilir.
  - Eşitlikte daha yeni tamamlanan; o da eşitse başlığa göre alfabetik ilk.
  - Puansız kayıt aday olmaz. Hiç puan yoksa alan boş kalır; kart gizlenmeli ya da "Bu yıl puan vermedin" yazmalı.
- **En yoğun ay:**
  - En çok tamamlanan ay seçilir.
  - Eşitlikte yıl içinde önce gelen ay.
- **Süre:**
  - Yalnızca tamamlananlar sayılır.
  - Film: dakika / 60.
  - Oyun: RAWG'ın oyuncu ortalaması (saat).
  - Dizi: bölüm sayısı × 45 dk. Bu, İstatistik izleme süresi kartıyla aynı varsayım.
  - Kitap süreye çevrilmez; sayfa olarak ayrı toplanır.
  - Süresi ya da sayfası bilinmeyen (boş ya da 0) kayıt toplama katılmaz ve `unknownLengthCount` içinde sayılır. Dizinin bölüm süresi bilinmiyorsa toplama girmez.
- **Az veri:**
  - 3'ten az tamamlanan varsa `hasEnoughData == false` olur; ekran boş durumu gösterir.
  - Hiç tamamlanan yoksa `isEmpty == true`.
- **RAWG:** Yıl içinde oyun tamamlandıysa ya da en iyi içerik bir oyunsa `showsGameSource == true` olur. Kartta `gameSourceNote` gösterilmelidir.

## Testler

`test/wrapped_service_test.dart` (27 test) şunları kapsar:
- yıl süzgeci (2025 ve 2026 aynı kütüphaneyle farklı; 31 Aralık / 1 Ocak sınırı; tarihsiz eski kayıt),
- alan dağılımı,
- tür eşitliği ve yer tutucu tür,
- en iyi içerik eşitliği ve puansız durum,
- en yoğun ay eşitliği,
- süre: film dk→saat, oyun saat, kitap sayfa, bilinmeyen süre,
- boş yıl ve boş kütüphane,
- 3 içerik sınırı,
- rozet sayısı,
- RAWG notu,
- örnek verinin tutarlılığı.
