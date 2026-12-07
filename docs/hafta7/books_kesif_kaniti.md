# Google Books keşif kanıtı (Hafta 7)

**Hazırlayan:** Abdulkadir · **Tarih:** 8 Aralık 2026 · Kabul kriteri **API-4** ve **API-5**

Canlı sorgular `https://www.googleapis.com/books/v1/volumes?q=subject:<konu>&country=TR&maxResults=20&printType=books`
adresiyle, env.json'daki anahtarla yapıldı. Anahtar bu belgede ve çıktılarda yer almaz.

## Sonuç

| Tür (GenreMap) | Google Books konusu (`booksSubject`) | totalItems | Değerlendirme |
|---|---|---|---|
| Savaş | `"war stories"` | 200 | Tamamı savaş romanı/hikâyesi (Catch-22, Savaş ve Barış, Silahlara Veda, Çanlar Kimin İçin Çalıyor) |
| Bilim kurgu | `"science fiction"` | 200 | Tamamı bilim kurgu (Dune, Neuromancer, Solaris, Cesur Yeni Dünya, 1984) |
| Macera | `adventure` | 200 | Tamamı macera (Define Adası, Robinson Crusoe, Tom Sawyer, Beyaz Diş) |

Konu filtresi (`subject:`) türü kitabın konu bilgisinden süzer; başlıkta kelime geçmesine dayanmaz.
Bu yüzden **doğrulanmış sağlayıcı filtresi** olarak kullanılır (sözleşme bölüm 5).

## Savaş için konu seçimi

| Denenen konu | totalItems | Gözlem |
|---|---|---|
| `war` | 200 | Konu doğru ama çoğu tarih/felsefe kitabı (How Wars Begin, Just Wars Holy Wars); 20 sonuçta 2 roman |
| `"war stories"` | 200 | 20 sonucun 20'si roman/hikâye → **seçildi** |
| `"war & military"` | 12 | Sonuç az |
| `"world war, 1939-1945"` | 200 | Çoğu tarih kitabı |

## Kategoriler neden tek başına yetmiyor

`subject:adventure` sonuçlarının yaklaşık yarısında kategori yalnızca "Fiction" ya da "Juvenile Fiction"
(Robinson Crusoe, Beyaz Diş, Tom Sawyer). Kanıt yalnızca kategoriden alınsaydı doğru adayların yarısı elenirdi.

## Servisteki kural (`GoogleBooksService.getByGenre`)

1. Önce konu filtresi: `subject:"war stories"`. Buradan gelen her kitaba GenreMap etiketi ("Savaş") yazılır.
2. Konu sorgusu boş dönerse eski yedek sorgular (düz kelime) denenir; bu kitaplara tür etiketi **yazılmaz**,
   yalnızca kendi kategorisi türü taşıyorsa ("Fiction / War & Military", "Adventure stories") etiketlenir.
3. Her kitapta kendi kategorilerinden kanıtlanan etiketler de eklenir; Detay'a girince etiket kaybolmaz.
4. API puanı 5'lik → 10'luk (×2); puan yoksa 0.

## Ham çıktı (ilk 20 sonuç, başlık | kategori)

### subject:"war stories"
Catch-22 | Fiction · War and Peace | Fiction · Fight Club | Fiction · Invasion of the Sea | Fiction ·
Across the River and Into the Trees | Fiction · Wolf Totem | Fiction · Monstrous Regiment | Fiction ·
Chronicle in Stone | Fiction · Starship Troopers | Fiction · The Sorrow of Belgium | Fiction ·
A Farewell to Arms | Fiction · Allah is Not Obliged | Fiction · Distant Star | Fiction · Sophie's Choice | Fiction ·
Sarah's Key | Fiction · Under Fire | Fiction · For Whom the Bell Tolls | Fiction · Live and Remember | Fiction ·
The Ship of Widows | Fiction

### subject:"science fiction"
Gravity's Rainbow · Orwell's Nineteen Eighty-four · Second Foundation · Solaris · Childhood's End · Neuromancer ·
The Dispossessed · Aelita · Parable of the Talents · Brave New World · Starship Troopers · I Am Legend · Dune ·
Never Let Me Go · The Cyberiad · Blue Mars · The Hitchhiker's Guide to the Galaxy · Blade Runner ·
Rocannon's World · The Eye of the World

### subject:adventure
Treasure Island | Adventure · The Ironwood Tree · Robinson Crusoe | Fiction · Hatchet | Juvenile Fiction ·
White Fang | Juvenile Fiction · The Siege of Macindaw · The Adventures of Tom Sawyer | Juvenile Fiction ·
Emil and the Detectives | Adventure · The Bourne Identity | Adventure · Fantastic Mr. Fox ·
Harry Potter and the Chamber of Secrets | Adventure · Life of Pi | Action and adventure fiction ·
Jungle Book | Adventure
