/// Aramada metinleri karşılaştırılabilir hale getirir (Ahmet).
///
/// Kullanıcı "sefiller", "SEFİLLER" ya da "Séfiller" yazsa da aynı sonucu
/// bulsun diye:
/// - Türkçe kurallarıyla küçük harfe çevirir (İ → i, I → ı),
/// - Türkçe ve diğer aksanlı harfleri sadeleştirir (ı → i, ş → s, é → e...),
/// - kesme işaretlerini siler ("Ender's" → "enders"), diğer noktalama ve
///   sembolleri boşluğa çevirir ("Bilim-kurgu" → "bilim kurgu"),
/// - baştaki, sondaki ve tekrarlanan boşlukları temizler.
///
/// Rakamlar ve Latin dışı harfler korunur.
///
///   normalize('  Çalıkuşu: İlk  Baskı ')  // 'calikusu ilk baski'
///   normalize("Türkiye'de")              // 'turkiyede'
String normalize(String text) {
  final lower = text.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    // Birleşik aksan işaretleri ("e" + "´") silinir.
    if (rune >= 0x0300 && rune <= 0x036F) continue;
    final char = String.fromCharCode(rune);
    final folded = _folds[char];
    if (folded != null) {
      out.write(folded);
    } else if (_apostrophes.contains(char)) {
      continue;
    } else if (_isWordChar(rune)) {
      out.write(char);
    } else {
      out.write(' ');
    }
  }
  return out.toString().trim().replaceAll(_spaces, ' ');
}

/// [text] içinde [query] geçiyor mu? İkisi de [normalize] edilerek bakılır;
/// boş sorgu her metinle eşleşir.
bool normalizedContains(String text, String query) =>
    normalize(text).contains(normalize(query));

final _spaces = RegExp(r'\s+');

const _apostrophes = {"'", '’', '‘', '`', '´', 'ʼ'};

/// Harf, rakam ya da Latin dışı bir yazı karakteri mi? Noktalama, sembol ve
/// boşluklar false döner.
bool _isWordChar(int rune) {
  if (rune >= 0x30 && rune <= 0x39) return true; // 0-9
  if (rune >= 0x61 && rune <= 0x7A) return true; // a-z
  if (rune < 0xC0) return false; // ASCII ve Latin-1 noktalama/semboller
  if (rune == 0xD7 || rune == 0xF7) return false; // × ÷
  if (rune >= 0x2000 && rune <= 0x2BFF) return false; // tırnak, tire, ok...
  if (rune >= 0x3000 && rune <= 0x303F) return false; // CJK noktalama
  return true;
}

/// Sadeleştirilen harfler (küçük harf haliyle).
const Map<String, String> _folds = {
  'ı': 'i', 'ş': 's', 'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ü': 'u', //
  'â': 'a', 'î': 'i', 'û': 'u', //
  'à': 'a', 'á': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a',
  'ą': 'a', 'æ': 'ae', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e', 'ę': 'e',
  'ě': 'e', //
  'ì': 'i', 'í': 'i', 'ï': 'i', 'ī': 'i', 'į': 'i', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o', 'ō': 'o', 'ő': 'o',
  'œ': 'oe', //
  'ù': 'u', 'ú': 'u', 'ū': 'u', 'ů': 'u', 'ű': 'u', 'ų': 'u', //
  'ý': 'y', 'ÿ': 'y', //
  'ñ': 'n', 'ń': 'n', 'ň': 'n', //
  'ć': 'c', 'č': 'c', 'ś': 's', 'š': 's', 'ź': 'z', 'ż': 'z', 'ž': 'z',
  'ł': 'l', 'ď': 'd', 'đ': 'd', 'ť': 't', 'ř': 'r', 'ß': 'ss', 'ð': 'd',
  'þ': 'th',
};
