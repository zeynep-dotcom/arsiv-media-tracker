# Hafta 5 Kabul Kriterleri

**Hazırlayan:** Ahmet · **Hafta lideri:** Ecenur · **Konu:** Arama ve filtreler

Bir hedefin "bitti" sayılması için kendi bölümündeki maddelerin hepsi geçmelidir.
Maddeler güncel `main` üzerinde, gerçek Firebase projesiyle ve `--dart-define-from-file=env.json`
ile denenir. Kanıt (ekran görüntüsü veya kısa video) PR açıklamasına eklenir; ekran görüntüleri
Hafta 5 sunumunda da kullanılır.

## 1. Gelişmiş filtreler (Enes)

- [ ] FLT-1: Ara ekranındaki tip çiplerinde Tümü / Filmler / Diziler / Kitaplar / Oyunlar bulunur; seçilen çip sonuçları o türe süzer.
- [ ] FLT-2: Yıl aralığı filtresi (başlangıç ve bitiş yılı) yalnızca o aralıkta çıkan içerikleri gösterir; yılı bilinmeyen içerik aralık seçiliyken gizlenir.
- [ ] FLT-3: En düşük puan filtresi, puanı (10 üzerinden) o değerin altında kalanları gizler.
- [ ] FLT-4: Sonuçlar popülerlik, puan ya da yıla göre sıralanabilir; seçilen sıralama ekranda görünür.
- [ ] FLT-5: Filtreler film, dizi, kitap ve oyun sonuçlarına aynı şekilde uygulanır.
- [ ] FLT-6: "Temizle" butonu bütün filtreleri ve sıralamayı varsayılana döndürür.
- [ ] FLT-7: Filtreye uyan sonuç yoksa "Bu filtrelerle sonuç yok" yazar.
- [ ] FLT-8: Filtre mantığı `SearchFilter.apply` içinde, arayüzden bağımsız test edilir (`test/search_filter_test.dart`).

## 2. Akıllı arama (Ahmet)

- [ ] ARA-1: Arama büyük/küçük harften ve Türkçe karakterden bağımsızdır: "sefiller", "SEFİLLER" ve "Sefiller" aynı sonucu verir; "ışık" ile "isik" eşleşir.
- [ ] ARA-2: Aksan ve noktalama aramayı bozmaz: "miserables" "Les Misérables"ı, "enders game" "Ender's Game"i bulur.
- [ ] ARA-3: Yazarken her harfte istek gitmez; yazmayı bırakınca 400 ms sonra her kaynağa tek istek gider.
- [ ] ARA-4: Önceki bir aramanın geç gelen sonucu, yeni aramanın sonuçlarının üzerine yazılmaz.
- [ ] ARA-5: Arama kutusu boşken ya da 2 harften kısayken API'ye istek gitmez; bu durumda son aramalar listesi ve popüler içerikler görünür.
- [ ] ARA-6: Arama silinince popüler içerikler yeniden istek atılmadan geri gelir.
- [ ] ARA-7: `normalize` fonksiyonu `lib/core/text_normalizer.dart` içindedir; son aramalar ve Kütüphanem araması da aynı fonksiyonu kullanır.

## 3. Son aramalar ve yazar sayfası (Abdulkadir)

- [ ] SON-1: Ara ekranı boşken en fazla 10 son arama listelenir, en yenisi en üstte.
- [ ] SON-2: Aynı arama tekrar yapılınca (Türkçe karakter ve büyük/küçük harf farkı olsa da) listede ikinci kez görünmez, başa çıkar.
- [ ] SON-3: Son aramaya dokununca arama tekrar yapılır.
- [ ] SON-4: Her satır tek tek silinebilir; "Tümünü temizle" listenin hepsini siler.
- [ ] SON-5: Son aramalar uygulama kapatılıp açılınca yerinde durur.
- [ ] SON-6: Kitap Detay'ında yazar adına dokununca "Yazarın diğer kitapları" ekranı açılır; liste sona kaydırılınca sonraki sayfa yüklenir.
- [ ] SON-7: Yazarın başka kitabı yoksa ya da istek başarısız olursa ekranda açık bir mesaj görünür, uygulama çökmez.

## 4. Dizi desteği (Ali Kağan)

- [ ] DİZ-1: Ara ekranında dizi adıyla arama yapılınca dizi sonuçları görünür.
- [ ] DİZ-2: Dizi Detay'ında sezon sayısı, bölüm sayısı, türler ve Türkçe özet görünür.
- [ ] DİZ-3: Türkiye'de izlenebildiği platformlar film bölümündeki widget'la gösterilir; platform yoksa bölüm hiç görünmez.
- [ ] DİZ-4: Dizi kütüphaneye eklenebilir; uzunluk birimi "bölüm" olarak görünür ("12 / 24 bölüm").
- [ ] DİZ-5: Diziler mevcut film, kitap ve oyun ekranlarını bozmaz (Keşfet, Kütüphanem, İstatistik açılır).

## 5. Kütüphanem içinde arama (Ece)

- [ ] KAR-1: Kütüphanem'in üstünde bir arama çubuğu bulunur.
- [ ] KAR-2: Yazdıkça liste ada ve yazar / yönetmen / geliştiriciye göre anında süzülür; Firestore'a ek okuma yapılmaz.
- [ ] KAR-3: Arama, durum çipleri ve sıralamayla birlikte çalışır.
- [ ] KAR-4: Arama Türkçe karakterden bağımsızdır (`normalize` kullanılır).
- [ ] KAR-5: Sonuç yoksa "Kütüphanende bu adla içerik yok" yazar.

## 6. Yıllık hedef (Akif, Emir)

- [ ] HDF-1: Ana sayfada hedef yoksa "Bir hedef koy" butonu görünür.
- [ ] HDF-2: Hedef diyaloğunda tür (kitap / film / oyun) ve sayı seçilir; sayı 1-500 arası olmalı, dışındaki değer kaydedilmez.
- [ ] HDF-3: Ana sayfadaki "2026 hedefim" kartında ilerleme halkası ve "12 / 20 kitap" gibi bir yazı görünür.
- [ ] HDF-4: İlerleme, o yıl "Tamamlandı" yapılan içerik sayısından hesaplanır; bir içerik tamamlanınca kart güncellenir.
- [ ] HDF-5: Hedef düzenlenebilir.
- [ ] HDF-6: Hedef `users/{uid}/goals/{year}` altında durur; uygulama yeniden açılınca yerinde, başka hesapta görünmez.

## 7. Kişisel not (Akif, Emir)

- [ ] NOT-1: "Notum" bölümü yalnızca kütüphanedeki içeriklerin Detay ekranında görünür.
- [ ] NOT-2: Not yazılır, kaydedilir ve düzenlenir; en fazla 1000 karakter olabilir.
- [ ] NOT-3: Not silinmeden önce onay sorulur.
- [ ] NOT-4: "Spoiler içeriyor" işaretli not bulanık görünür, dokununca açılır.
- [ ] NOT-5: Not `users/{uid}/notes/{itemId}` altında durur; başka hesapta görünmez.
- [ ] NOT-6: İçerik kütüphaneden silinince notu da silinir.
- [ ] NOT-7: Kayıt reddedilirse "Kaydedilemedi. Tekrar dene." görünür.

## 8. Kalite kontrolü (Zeynep)

- [ ] KAL-1: `test/note_store_test.dart`, `test/search_filter_test.dart` ve `test/text_normalizer_test.dart` geçer.
- [ ] KAL-2: `test/widgets/` altında koleksiyon ekranı ve birimli ilerleme kaydırıcısı için widget testleri bulunur.
- [ ] KAL-3: CI her PR'da `flutter test --coverage` çalıştırır; coverage oranı PR'da görünür.
- [ ] KAL-4: `flutter analyze` uyarısız, `flutter test` geçer; depoda API anahtarı ya da parola yoktur.
- [ ] KAL-5: UML class diyagramında UserNote, NoteStore, ReadingGoal, GoalStore, RecentSearchStore ve SearchFilter bulunur.
- [ ] KAL-6: PR'lar plandaki sırayla birleştirilir: Akif → Ali Kağan → Ahmet → Emir → Enes → Abdulkadir → Ece.
