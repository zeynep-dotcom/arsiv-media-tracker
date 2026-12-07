// Kullanım kılavuzundan Kılavuz asistanının indeksini üretir (Hafta 6 · Akif).
//
// Çalıştırma (proje kökünde):
//   dart run tool/build_guide_index.dart
//   dart run tool/build_guide_index.dart --girdi tool/guide_sample.md
//   dart run tool/build_guide_index.dart --sayfalar docs/hafta6/sayfalar.json
//
// Seçenekler:
//   --girdi     Kılavuz Markdown dosyası  (varsayılan: docs/kullanim_kilavuzu.md)
//   --cikti     Üretilecek indeks          (varsayılan: assets/guide/guide_index.json)
//   --sayfalar  {"4.3": 9, ...} biçiminde sayfa listesi; kılavuzdaki
//               <!-- sayfa: N --> işaretlerinin üstüne yazar. PDF üretilince
//               sayfa numaraları buradan verilir.
//
// Kılavuzun yazım biçimi (Ahmet ve Zeynep için):
//
//   # 4 Koleksiyonlar                  ← üst bölüm: tek numara
//
//   ## 4.3 Koleksiyon nasıl silinir    ← alt bölüm: "4.3" gibi numara
//   <!-- sayfa: 9 -->                  ← isteğe bağlı; PDF sayfası
//   Örnek sorular: Koleksiyon nasıl silinir? | Listemi nasıl silerim?
//
//   Bölüm metni. Paragraflar boş satırla ayrılır.
//   ![Koleksiyon menüsü](img/koleksiyon_menu.png)   ← indekse girmez
//
// - Numarasız başlıklar (kılavuzun adı gibi) indekse girmez.
// - "Örnek sorular:" satırı tek satırda "|" ile ya da altında "- " ile
//   başlayan maddeler olarak yazılabilir.
// - Kalın yazı, bağlantı ve resim işaretleri metinden temizlenir.
//
// Bir hata varsa (aynı numara iki kez, hiç bölüm yok) dosya yazılmaz ve
// komut 1 koduyla biter. Uyarılar (boş metin, örnek soru yok, 120 kelimeden
// uzun bölüm) yazdırılır ama indeks yine üretilir.

import 'dart:convert';
import 'dart:io';

import 'package:arsiv_app/models/guide_section.dart';

/// Bir alt bölüm en fazla bu kadar kelime olsun (planda ~120).
const maxWords = 120;

/// Markdown'dan indeks üretmenin sonucu.
class GuideBuildResult {
  GuideBuildResult(this.index, this.errors, this.warnings);

  final GuideIndex index;
  final List<String> errors;
  final List<String> warnings;

  bool get ok => errors.isEmpty;
}

final _heading = RegExp(r'^#{1,6}\s+(\d+(?:\.\d+)*)\.?\s+(.+?)\s*#*\s*$');
final _anyHeading = RegExp(r'^#{1,6}\s');
final _pageMark = RegExp(r'^<!--\s*sayfa\s*:\s*(\d+)\s*-->$', caseSensitive: false);
final _comment = RegExp(r'^<!--.*-->$');
final _questions =
    RegExp(r'^(?:\*\*)?(?:örnek\s+)?sorular(?:\*\*)?\s*:\s*(?:\*\*)?\s*(.*)$', caseSensitive: false);
final _bullet = RegExp(r'^\s*[-*]\s+(.+)$');
final _image = RegExp(r'^!\[[^\]]*\]\([^)]*\)\s*$');

/// [markdown] metnini alt bölümlere ayırır.
///
/// [pages] verilirse ("4.3" → 9) kılavuzdaki sayfa işaretlerinin yerine geçer.
/// [source] indeksin hangi dosyadan üretildiğini kaydetmek içindir.
GuideBuildResult buildGuideIndex(
  String markdown, {
  Map<String, int> pages = const {},
  String source = '',
}) {
  final errors = <String>[];
  final warnings = <String>[];
  final sections = <GuideSection>[];
  final seen = <String>{};

  var chapter = '';
  _Draft? draft;

  void finish() {
    final d = draft;
    if (d == null) return;
    draft = null;
    final text = _cleanText(d.lines);
    final section = GuideSection(
      id: GuideSection.idFor(d.number),
      number: d.number,
      title: d.title,
      chapter: d.chapter,
      page: pages[d.number] ?? d.page,
      text: text,
      questions: d.questions,
    );
    if (!seen.add(section.number)) {
      errors.add('${section.number}: bu numara iki kez kullanılmış.');
      return;
    }
    if (text.isEmpty) warnings.add('${section.number}: bölüm metni boş.');
    if (section.questions.isEmpty) {
      warnings.add('${section.number}: örnek soru yok.');
    }
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (words > maxWords) {
      warnings.add('${section.number}: $words kelime (en fazla ~$maxWords).');
    }
    sections.add(section);
  }

  var inQuestionList = false;
  for (final raw in const LineSplitter().convert(markdown)) {
    final line = raw.trimRight();
    final trimmed = line.trim();

    final h = _heading.firstMatch(trimmed);
    if (h != null) {
      inQuestionList = false;
      final number = h.group(1)!;
      final title = _cleanInline(h.group(2)!);
      if (!number.contains('.')) {
        finish();
        chapter = title;
      } else {
        finish();
        draft = _Draft(number, title, chapter);
      }
      continue;
    }
    if (_anyHeading.hasMatch(trimmed)) {
      // Numarasız başlık: kılavuzun adı ya da ara başlık; bölümü kapatır.
      inQuestionList = false;
      finish();
      continue;
    }

    final d = draft;
    if (d == null) continue; // ilk numaralı başlıktan önceki giriş metni

    final page = _pageMark.firstMatch(trimmed);
    if (page != null) {
      d.page = int.parse(page.group(1)!);
      continue;
    }
    if (_comment.hasMatch(trimmed) || _image.hasMatch(trimmed)) continue;

    final q = _questions.firstMatch(trimmed);
    if (q != null) {
      final rest = q.group(1)!.trim();
      if (rest.isEmpty) {
        inQuestionList = true;
      } else {
        d.questions.addAll(
            rest.split('|').map(_cleanInline).where((s) => s.isNotEmpty));
      }
      continue;
    }
    if (inQuestionList) {
      final b = _bullet.firstMatch(line);
      if (b != null) {
        final s = _cleanInline(b.group(1)!);
        if (s.isNotEmpty) d.questions.add(s);
        continue;
      }
      if (trimmed.isEmpty) continue;
      inQuestionList = false;
    }
    d.lines.add(line);
  }
  finish();

  if (sections.isEmpty) {
    errors.add('Hiç alt bölüm bulunamadı ("## 4.3 Başlık" biçiminde olmalı).');
  }
  for (final number in pages.keys) {
    if (!seen.contains(number)) {
      warnings.add('Sayfa listesinde olup kılavuzda olmayan bölüm: $number');
    }
  }
  return GuideBuildResult(
    GuideIndex(sections: sections, source: source),
    errors,
    warnings,
  );
}

class _Draft {
  _Draft(this.number, this.title, this.chapter);

  final String number;
  final String title;
  final String chapter;
  int page = 0;
  final questions = <String>[];
  final lines = <String>[];
}

/// Paragrafları korur, Markdown işaretlerini ve fazla boş satırları atar.
String _cleanText(List<String> lines) {
  final paragraphs = <String>[];
  final current = <String>[];
  void flush() {
    if (current.isNotEmpty) {
      paragraphs.add(current.join('\n'));
      current.clear();
    }
  }

  for (final line in lines) {
    if (line.trim().isEmpty) {
      flush();
    } else {
      current.add(_cleanInline(line.trim()));
    }
  }
  flush();
  return paragraphs.join('\n\n').trim();
}

/// Satır içi Markdown: **kalın**, __kalın__, `kod`, [metin](adres).
String _cleanInline(String text) => text
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!)
    .replaceAll('**', '')
    .replaceAll('__', '')
    .replaceAll('`', '')
    .trim();

Future<void> main(List<String> args) async {
  String option(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final input = option('girdi', 'docs/kullanim_kilavuzu.md');
  final output = option('cikti', 'assets/guide/guide_index.json');
  final pagesPath = option('sayfalar', '');

  final file = File(input);
  if (!file.existsSync()) {
    stderr.writeln('Kılavuz bulunamadı: $input');
    exitCode = 1;
    return;
  }

  var pages = const <String, int>{};
  if (pagesPath.isNotEmpty) {
    final raw = jsonDecode(File(pagesPath).readAsStringSync()) as Map;
    pages = {
      for (final e in raw.entries) '${e.key}': (e.value as num).toInt(),
    };
  }

  final result = buildGuideIndex(
    file.readAsStringSync(),
    pages: pages,
    source: input.replaceAll(r'\', '/'),
  );
  for (final w in result.warnings) {
    stdout.writeln('Uyarı: $w');
  }
  if (!result.ok) {
    for (final e in result.errors) {
      stderr.writeln('Hata: $e');
    }
    stderr.writeln('İndeks yazılmadı.');
    exitCode = 1;
    return;
  }

  final out = File(output);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(result.index.encode());
  stdout.writeln(
      '${result.index.sections.length} bölüm → $output (${result.warnings.length} uyarı)');
}
