import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:share_plus/share_plus.dart';

/// "Verilerimi dışa aktar" (Hafta 8 · Akif): kullanıcının ARŞİV'deki
/// verisini okunabilir tek bir JSON dosyasında toplar ve paylaşım menüsüyle
/// gönderir.
///
/// Dosyada: hesap bilgisi (ad, e-posta, üyelik), tür tercihleri, gizlenen
/// öneriler, kütüphane, koleksiyonlar, notlar ve yıllık hedefler.
/// Dosyada olmayanlar: şifre, oturum anahtarı, hesap kimliği (uid) ve
/// users/{uid} belgesindeki bilinmeyen alanlar. Hesap belgesinden yalnızca
/// [accountFields] ve [preferenceFields] alınır; ileride belgeye eklenen bir
/// alan kendiliğinden dosyaya girmez.
///
/// Veri telefondan yalnızca kullanıcı paylaşım menüsünde bir yer seçince
/// çıkar.
class DataExportService {
  DataExportService({Future<void> Function(ShareParams params)? share})
    : _share = share ?? _systemShare;

  /// Dosya biçiminin sürümü; alanlar değişirse artırılır.
  static const formatVersion = 1;

  /// Hesap belgesinden dosyaya giren alanlar.
  static const accountFields = ['name', 'email', 'plan', 'createdAt'];

  /// Hesap belgesindeki tercih alanları.
  static const preferenceFields = ['favoriteGenres', 'dismissedIds'];

  /// users/{uid} altındaki alt koleksiyonlar; dosyada aynı adla yer alır.
  static const subcollections = ['library', 'collections', 'notes', 'goals'];

  /// Kart görseli için tutulan renkler; kullanıcı verisi değil.
  static const _uiOnlyKeys = {'artColors'};

  final Future<void> Function(ShareParams params) _share;

  static Future<void> _systemShare(ShareParams params) async {
    await SharePlus.instance.share(params);
  }

  /// "arsiv-verilerim-2026-12-08.json"
  static String fileNameFor(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'arsiv-verilerim-${date.year}-${two(date.month)}-${two(date.day)}'
        '.json';
  }

  /// [userDoc] (users/{uid}) ve alt koleksiyonlarını okuyup dosya içeriğini
  /// kurar. Bir okuma başarısız olursa hata fırlatır; eksik dosya
  /// üretilmez.
  Future<Map<String, dynamic>> collect(
    DocumentReference<Map<String, dynamic>> userDoc, {
    DateTime? now,
  }) async {
    final results = await Future.wait([
      userDoc.get(),
      for (final name in subcollections) userDoc.collection(name).get(),
    ]);
    final account =
        (results.first as DocumentSnapshot<Map<String, dynamic>>).data() ??
        const <String, dynamic>{};

    final export = <String, dynamic>{
      'app': 'ARŞİV',
      'formatVersion': formatVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'account': {
        for (final key in accountFields)
          if (account[key] != null) key: _readable(key, account[key]),
      },
      'preferences': {
        for (final key in preferenceFields)
          key: _readable(key, account[key] ?? const []),
      },
    };

    var i = 1;
    for (final name in subcollections) {
      final snapshot = results[i++] as QuerySnapshot<Map<String, dynamic>>;
      final docs = [...snapshot.docs]..sort((a, b) => a.id.compareTo(b.id));
      export[name] = [
        for (final doc in docs) {'id': doc.id, ..._readableMap(doc.data())},
      ];
    }
    return export;
  }

  /// Girintili, insanın okuyabileceği JSON.
  static String encode(Map<String, dynamic> export) =>
      const JsonEncoder.withIndent('  ').convert(export);

  /// Veriyi toplar ve paylaşım menüsünü açar.
  Future<void> exportAndShare(
    DocumentReference<Map<String, dynamic>> userDoc,
  ) async {
    final now = DateTime.now();
    final json = encode(await collect(userDoc, now: now));
    final fileName = fileNameFor(now);
    await _share(
      ShareParams(
        subject: 'ARŞİV verilerim',
        files: [
          XFile.fromData(
            utf8.encode(json),
            mimeType: 'application/json',
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
      ),
    );
  }

  static Map<String, dynamic> _readableMap(Map<String, dynamic> map) => {
    for (final entry in map.entries)
      if (!_uiOnlyKeys.contains(entry.key))
        entry.key: _readable(entry.key, entry.value),
  };

  /// Firestore değerlerini JSON'a uygun ve okunur hâle getirir: zaman
  /// damgaları ve "...At" alanlarındaki milisaniyeler ISO tarihine çevrilir;
  /// metin, sayı, liste ve harita dışındaki değerler atılır.
  static Object? _readable(String key, Object? value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is int && key.endsWith('At')) {
      return DateTime.fromMillisecondsSinceEpoch(value).toIso8601String();
    }
    if (value is Map) {
      return _readableMap(Map<String, dynamic>.from(value));
    }
    if (value is List) {
      return [for (final item in value) _readable('', item)];
    }
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    // Belge yolu gibi değerler hesap kimliğini (uid) içerebilir; dosyaya
    // girmez.
    return null;
  }
}
