# Hafta 7 Kabul Kriterleri

**Hazırlayan:** Ahmet · **Hafta lideri:** Emir Yusuf · **Konu:** "Bu içerikten keşfet"

Bir parçanın "bitti" sayılması için kendi bölümündeki maddelerin hepsi geçmelidir. Sabit testler
gerçek servis ya da API anahtarı istemez; gerçek API denemesi `flutter run --dart-define-from-file=env.json`
ile ayrıca yapılır ve kanıt (ekran görüntüsü, commit, cihaz) PR'a eklenir. Ortak kurallar
`docs/hafta7/kesif_sozlesmesi.md` dosyasındadır.

## 1. Seçim ekranı (Ece; veri Akif)

- [ ] SEC-1: Keşfet'te "Bu içerikten keşfet" düğmesi vardır; açılan ekranın başlığı da aynıdır.
- [ ] SEC-2: Listede yalnızca mevcut hesabın **Tamamlandı** film, kitap ve oyunları görünür; planlanan, devam eden, yarım kalan ve dizi kayıtları görünmez.
- [ ] SEC-3: Kartlarda afiş, başlık ve tür rozeti vardır; bir karta dokununca yalnızca o içerik seçili olur.
- [ ] SEC-4: "Ne keşfetmek istersin?" alanında kaynaktan farklı iki hedef görünür (film → Kitap/Oyun, kitap → Film/Oyun, oyun → Film/Kitap).
- [ ] SEC-5: Kaynak ve hedef seçilmeden "Önerileri bul" kapalıdır; ikisi seçilince açılır.
- [ ] SEC-6: Kaynak değişince yeni kaynağa uymayan hedef temizlenir.
- [ ] SEC-7: "Önerileri bul" seçilen kaynak ve hedefle `DiscoveryRequest` kurup sonuç ekranını açar.
- [ ] SEC-8: Sonuç ekranından dönünce seçimler korunur.
- [ ] SEC-9: Yüklenirken gösterge, hatada "Kütüphanen yüklenemedi" ve **Tekrar dene**, tamamlanmış kayıt yoksa "Önce bir içeriği tamamla" ve **Kütüphanem'e git** görünür. Veri gelmeden "tamamladığın içerik yok" yazısı görünmez.

## 2. Kaynak verisi ve hesap ayrımı (Akif)

- [ ] VER-1: Kaynak listesi gerçek kullanıcı verisinden (LibraryStore) gelir; yeni Firestore koleksiyonu açılmaz.
- [ ] VER-2: Yükleniyor, hazır-dolu, hazır-boş ve yükleme-hatası durumları ayrıdır.
- [ ] VER-3: Seçili kaynak kütüphaneden silinir ya da Tamamlandı durumundan çıkarsa seçim geçersiz olur; eski kaynakla yeni istek başlatılamaz.
- [ ] VER-4: A hesabında seçilen kaynak, seçim ve sonuç B hesabında görünmez; geç gelen A okuması B'ye yazılmaz (`test/discovery_sources_test.dart`).
- [ ] VER-5: Not, hedef, koleksiyon kayıtları ve güvenlik kuralları değişmez.

## 3. Öneri motoru (Ahmet)

- [ ] MOT-1: `recommendFrom` tek kaynak ve tek hedefle çalışır; kaynakla aynı alan ya da dizi hedef olarak kabul edilmez.
- [ ] MOT-2: Altı yönün (Film→Kitap, Film→Oyun, Kitap→Film, Kitap→Oyun, Oyun→Film, Oyun→Kitap) her biri sabit verilerle test edilir; yalnızca hedef alanın servisine istek gider.
- [ ] MOT-3: Her önerinin `matchedGenres` alanı boş değildir ve her tür adayın kendi verisinde bulunur; sorgulanan tür adaya etiket olarak eklenmez.
- [ ] MOT-4: Gerekçe yalnızca seçilen kaynağa dayanır: kaynak değişince eşleşen içerikler ve gerekçe de değişir.
- [ ] MOT-5: Kütüphanedeki her durumdaki kayıt, kaynağın kendisi, başka alandan içerik ve tekrarlar elenir; film ve oyunun aynı sayısal kimliği karışmaz.
- [ ] MOT-6: En fazla 6 öneri döner.
- [ ] MOT-7: Puan %70 ortak tür oranı + %30 API puanıdır; puanı olmayan aday elenmez, puanlıların arkasında kalır; eşitlikte sıra girdi sırasından bağımsızdır.
- [ ] MOT-8: Kaynak türü eşlenemezse `genreNotFound` (istek atılmaz), aday yoksa `noMatch`, hedef servisin bütün istekleri hata verirse `serviceError` döner; tek türün hatası diğer türlerin sonuçlarını engellemez.
- [ ] MOT-9: Keşfet'teki "Bu haftanın önerisi"nin davranışı ve testleri değişmez.
- [ ] MOT-10: `test/recommend_from_test.dart` geçer.

## 4. Sonuç ekranı (Emir)

- [ ] SON-1: Başlık seçilen kaynağı ve hedefi taşır ("Cephe Yolculuğu filminden kitap önerileri").
- [ ] SON-2: En fazla 6 kart görünür; kartta afiş, başlık, içerik alanı ve varsa API puanı vardır.
- [ ] SON-3: "Neden önerildi?" gerçek kaynak adını ve `matchedGenres` türlerini gösterir; metin başlıktan tahmin edilmez.
- [ ] SON-4: Kartın **Detay** düğmesi doğru içeriğin Detay ekranını açar; oradan kütüphaneye eklenen içerik geri dönünce sonuçlardan çıkar.
- [ ] SON-5: Yükleniyor, ortak tür bulunamadı, uygun eşleşme yok ve servis hatası ayrı mesajlarla gösterilir; hatada **Tekrar dene** aynı isteği yeniler.
- [ ] SON-6: **Seçimi değiştir** seçim ekranına önceki seçimler korunarak döner.
- [ ] SON-7: Kaynak ya da hedef değiştiğinde önceki isteğin geç gelen cevabı yeni başlığın altında görünmez.

## 5. Üç gerçek hedef (Ali Kağan, Abdulkadir, Enes)

- [ ] API-1: Kitap → Film ve Oyun → Film yönlerinde gerçek TMDB filmleri gelir; film kartı doğru Detay'ı açar ve kütüphaneye eklenir (Ali Kağan).
- [ ] API-2: Film → Kitap ve Oyun → Kitap yönlerinde gerçek Google Books kitapları gelir; kitap Detay'ı ve ekleme doğru kimlikle çalışır (Abdulkadir).
- [ ] API-3: Film → Oyun ve Kitap → Oyun yönlerinde gerçek RAWG oyunları gelir; RAWG kaynak gösterimi görünür (Enes).
- [ ] API-4: Savaş, Bilim kurgu ve Macera her sağlayıcıda doğrulanır (3 tür × 3 sağlayıcı); canlı sorgu kanıtında API anahtarı görünmez.
- [ ] API-5: Her servis türü yalnızca kendi verisinden ya da doğrulanmış filtreden kanıtladığında `genres` listesine yazar; genel liste ilgili türdenmiş gibi etiketlenmez.
- [ ] API-6: API puanı ortak modele 0-10 olarak yazılır; puan yoksa 0.
- [ ] API-7: Tür eşleme, eksik puan/kapak, boş liste ve servis hatası sabit cevaplarla test edilir (`test/tmdb_discovery_test.dart`, `test/books_discovery_test.dart`, `test/rawg_discovery_test.dart`).

## 6. Doğrulanmış sürüm (Zeynep; herkes kendi kanıtı)

- [ ] TES-1: `docs/hafta7/capraz_kesif_test_raporu.md` altı yönü ayrı satırlarla anlatır: kaynak, hedef, beklenen, gerçekleşen, commit ve kanıt.
- [ ] TES-2: Boş kütüphane, yükleme hatası, ortak tür yok, aday yok, hedef API hatası, kütüphanedeki aday, kaynak değişimi ve A→B hesap değişimi denenmiştir.
- [ ] TES-3: Mevcut özellikler çalışmaya devam eder: dizi, arama, not, hedef, koleksiyon, istatistik, haftalık öneri ve çevrimdışı kılavuz asistanı.
- [ ] TES-4: Birleşik commit'te `flutter analyze` yeni uyarı vermez, `flutter test --coverage` geçer; bilinen SDK bilgi mesajları ayrı raporlanır.
- [ ] TES-5: Android APK adayı derlenir ve en az bir cihaz ya da emülatörde denenir.
- [ ] TES-6: Kılavuzda yeni ekranın bölümü vardır; PDF, indeks ve UML aynı sürümü anlatır.
- [ ] TES-7: Demo akışı baştan sona çalışır: savaş filmi → Kitap → sonuç ve gerekçe → Detay → Seçimi değiştir → Oyun → yeni sonuç → kaynağı kitaba değiştir → Film.
- [ ] TES-8: Açık kritik hata yoktur (açılmama, yanlış hesap verisi, temel akışın bozulması, veri kaybı).
