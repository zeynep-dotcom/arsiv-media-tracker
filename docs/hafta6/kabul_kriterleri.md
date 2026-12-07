# Hafta 6 Kabul Kriterleri

**Hazırlayan:** Ahmet · **Hafta lideri:** Zeynep · **Konu:** Kılavuz asistanı ve istatistik detayları

Bir hedefin "bitti" sayılması için kendi bölümündeki maddelerin hepsi geçmelidir.
Maddeler güncel `main` üzerinde denenir. Asistan maddeleri ayrıca **internet kapalıyken** ve
**emülatörde** denenir. Kanıt (ekran görüntüsü veya kısa video) PR açıklamasına eklenir; ekran
görüntüleri mentör sunumunda da kullanılır.

## 1. Kullanım kılavuzu (Ahmet, Zeynep)

- [ ] KLV-1: `docs/kullanim_kilavuzu.md` 8 üst bölümden oluşur: 1 Başlarken, 2 Keşfet ve arama, 3 Detay ve kütüphane, 4 Koleksiyonlar, 5 Notlar ve yıllık hedef, 6 İstatistikler, 7 Hesap ve Premium, 8 Sık sorulan sorular.
- [ ] KLV-2: Her alt bölümün "4.3" gibi bir numarası vardır ve aynı numara iki kez kullanılmaz.
- [ ] KLV-3: Her alt bölüm tek bir soruyu cevaplar ve en fazla yaklaşık 120 kelimedir.
- [ ] KLV-4: Her alt bölümün altında 2-3 örnek soru bulunur.
- [ ] KLV-5: Kılavuzdaki düğme ve ekran adları uygulamadakiyle birebir aynıdır (2. gün dondurulan ekranlara göre).
- [ ] KLV-6: Ekranları anlatan bölümlerde ekran görüntüsü vardır.
- [ ] KLV-7: Kılavuzda main'e girmemiş bir özellik anlatılmaz; birleşmeyen özelliğin bölümü son halden çıkarılır.
- [ ] KLV-8: `dart run tool/build_guide_index.dart` kılavuzdan hatasız indeks üretir; uyarı (boş metin, örnek soru yok, 120 kelimeyi aşan bölüm) çıkmaz.
- [ ] KLV-9: Kılavuzun PDF'i üretilmiştir; her bölüm başlığında bölüm numarası görünür.
- [ ] KLV-10: İndeksteki her bölümün sayfa numarası, o bölümün PDF'te başladığı sayfayla aynıdır.

## 2. Kılavuz indeksi (Akif)

- [ ] IDX-1: `assets/guide/guide_index.json` her bölüm için kimlik, bölüm no, başlık, üst bölüm adı, sayfa, metin ve örnek soruları içerir.
- [ ] IDX-2: Bölüm metninde Markdown işareti, yorum satırı ve resim bağlantısı kalmaz.
- [ ] IDX-3: Kılavuz değişince yalnızca indeks yeniden üretilir; uygulama kodunda değişiklik gerekmez.
- [ ] IDX-4: `test/guide_index_test.dart` geçer.

## 3. Asistanın doğru bölümü bulması (Abdulkadir, Akif)

- [ ] ARS-1: `GuideSearchService.search(soru)` en iyi 3 bölümü puanıyla döndürür.
- [ ] ARS-2: Soru ve bölümler ortak `normalize` fonksiyonuyla sadeleştirilir: "KOLEKSİYON NASIL SİLİNİR" ile "koleksiyon nasil silinir" aynı sonucu verir.
- [ ] ARS-3: "nasıl, ne, neden" gibi soru kelimeleri puana katılmaz.
- [ ] ARS-4: Başlık ve örnek sorulardaki eşleşmeler metindeki eşleşmeden daha yüksek puan alır.
- [ ] ARS-5: Zeynep'in 30 soruluk test setinde (`test/guide_questions.json`) doğru bölüm en az 24 soruda (%80) ilk sıradadır.
- [ ] ARS-6: Test setindeki kılavuzda olmayan 5 sorunun hepsinde sonuç "Bu konu kılavuzda yok" olur.
- [ ] ARS-7: Doğruluk oranı `test/guide_search_test.dart` içinde hesaplanır ve test %80'in altında kalırsa kırmızı olur.

## 4. Cevabın kılavuzdaki yeri göstermesi (Emir, Ece)

- [ ] CVP-1: Soru ve cevap balon olarak görünür; cevap balonunda bölümün metni olduğu gibi yer alır.
- [ ] CVP-2: Cevabın altında "Kılavuz · Bölüm 4.3 · s. 9" biçiminde kaynak etiketi vardır; sayfa bilinmiyorsa yalnızca bölüm numarası yazar.
- [ ] CVP-3: "Kılavuzda aç" kılavuz ekranını o bölümde açar; bölüme kaydırılır ve bölüm vurgulanır.
- [ ] CVP-4: Cevabın altında 2 ilgili bölüm çipi bulunur; çipe dokununca o bölüm cevap olarak gösterilir.
- [ ] CVP-5: Boş sohbet ekranında 4 örnek soru görünür; dokununca o soru sorulur.
- [ ] CVP-6: "Bu konu kılavuzda yok" cevabında kılavuz ekranına bağlantı vardır.
- [ ] CVP-7: Kılavuz ekranı bölümleri üst bölümlere göre gruplu listeler.
- [ ] CVP-8: Keşfet'in üst barındaki "?" düğmesi ve Hesabım'daki "Yardım ve kılavuz" asistanı açar.

## 5. Asistanın internetsiz çalışması (Akif, Abdulkadir)

- [ ] OFL-1: Telefon uçak modundayken asistan soru alır ve doğru cevabı gösterir.
- [ ] OFL-2: Asistan API anahtarı, `env.json` ya da ücretli bir servis olmadan çalışır.
- [ ] OFL-3: Asistan emülatörde çalışır.
- [ ] OFL-4: Soruyu gönderdikten sonra cevap 1 saniyenin altında gelir (emülatörde ölçülür).
- [ ] OFL-5: Asistan kılavuzda olmayan bir bilgi üretmez; gösterilen metin her zaman indeksteki bir bölümün metnidir.

## 6. İstatistik ekranının derinleşmesi (Ali Kağan, Enes, Akif)

- [ ] IST-1: İstatistik hesapları `StatsService` içindedir; `test/stats_service_test.dart` geçer.
- [ ] IST-2: Ekranın üstünde "Bu ay / Bu yıl / Tümü" seçici vardır; seçim değişince bütün kartlar ve grafikler o döneme göre yeniden hesaplanır.
- [ ] IST-3: Dönem, içeriğin tamamlanma tarihine göre belirlenir.
- [ ] IST-4: Puan dağılımı kartı kullanıcının verdiği 1-10 puanların sayısını ve ortalama puanı gösterir; puan yoksa açıklayıcı boş durum görünür.
- [ ] IST-5: İzleme süresi kartı tamamlanan film ve dizilerin toplam süresini saat olarak gösterir; süresi bilinmeyen içerik toplama katılmaz.
- [ ] IST-6: Oyun kartı toplam oynama süresini ve platform dağılımını gösterir; kartta RAWG kaynak gösterimi bulunur.
- [ ] IST-7: Seçilen dönemde veri yoksa her kartta açıklayıcı boş durum görünür; uygulama çökmez.

## 7. Kalite kontrolü ve teslim (Zeynep)

- [ ] KAL-1: CI her PR'da `flutter analyze` ve `flutter test` çalıştırır; Flutter sürümü sabittir.
- [ ] KAL-2: Coverage oranı GitHub Actions özetinde görünür.
- [ ] KAL-3: `flutter analyze` uyarısız, `flutter test` geçer; depoda API anahtarı ya da parola yoktur.
- [ ] KAL-4: UML class diyagramında GuideSection, GuideSearchService ve StatsService bulunur.
- [ ] KAL-5: PR'lar plandaki sırayla birleştirilir: Akif → Ahmet → Abdulkadir → Emir → Ece → Ali Kağan → Enes.
- [ ] KAL-6: Demo akışı baştan sona çalışır: Keşfet → "?" → "Koleksiyon nasıl silinir?" → cevap ve "Bölüm 4.3" etiketi → "Kılavuzda aç" → İstatistik ekranı.
- [ ] KAL-7: Sekiz kişi güncel `main`'i çalıştırabilir; Hafta 6 raporu ve sunumu hazırdır, Hafta 7 liderine devir yapılmıştır.
