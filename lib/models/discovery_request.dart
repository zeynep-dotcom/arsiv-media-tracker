import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';

/// "Bu içerikten keşfet" isteği (Hafta 7 · Ahmet): kullanıcının seçtiği tek
/// kaynak içerik ve öneri istediği hedef alan.
///
/// Kaynak ve hedef farklı alan olmalı (Film→Kitap/Oyun, Kitap→Film/Oyun,
/// Oyun→Film/Kitap); diziler bu akışta yoktur. Geçersiz istek kurulamaz:
/// yapıcı [ArgumentError] fırlatır. Seçim ekranı geçerli hedefleri
/// [targetsFor] ile gösterir.
class DiscoveryRequest {
  DiscoveryRequest({required this.sourceItem, required this.targetType}) {
    if (!supportedTypes.contains(sourceItem.type)) {
      throw ArgumentError.value(
        sourceItem.type,
        'sourceItem.type',
        'Bu akışta kaynak olamaz',
      );
    }
    if (!targetsFor(sourceItem.type).contains(targetType)) {
      throw ArgumentError.value(
        targetType,
        'targetType',
        'Hedef, kaynaktan farklı bir alan olmalı',
      );
    }
  }

  /// Bu akışta kaynak ya da hedef olabilen alanlar.
  static const supportedTypes = [
    ContentType.film,
    ContentType.book,
    ContentType.game,
  ];

  /// [source] alanından seçilebilecek iki hedef; desteklenmeyen alan için boş.
  static List<ContentType> targetsFor(ContentType source) =>
      supportedTypes.contains(source)
      ? [
          for (final type in supportedTypes)
            if (type != source) type,
        ]
      : const [];

  /// Kullanıcının seçtiği, kütüphanesinde "Tamamlandı" olan içerik.
  final ContentItem sourceItem;

  /// Öneri istenen alan.
  final ContentType targetType;

  /// Aynı kaynak ve hedef aynı istektir; sonuç ekranı gelen sonucun hâlâ
  /// geçerli istek için olup olmadığını bununla kontrol eder.
  @override
  bool operator ==(Object other) =>
      other is DiscoveryRequest &&
      other.sourceItem.id == sourceItem.id &&
      other.targetType == targetType;

  @override
  int get hashCode => Object.hash(sourceItem.id, targetType);

  @override
  String toString() =>
      'DiscoveryRequest(${sourceItem.type.name}:${sourceItem.id} → ${targetType.name})';
}
