/// Kullanıcının bir içeriğe yazdığı kişisel not (Detay › "Notum").
///
/// Her içerik için en fazla bir not vardır; belge kimliği içeriğin
/// kimliğidir: users/{uid}/notes/{itemId}.
class UserNote {
  UserNote({
    required this.itemId,
    required String text,
    this.hasSpoiler = false,
    DateTime? updatedAt,
  })  : text = cleanText(text),
        updatedAt = updatedAt ?? DateTime.now();

  /// Not en fazla bu kadar karakter olabilir (firestore.rules ile aynı).
  static const maxLength = 1000;

  final String itemId;
  final String text;

  /// "Spoiler içeriyor" işaretliyse not bulanık gösterilir.
  final bool hasSpoiler;
  final DateTime updatedAt;

  /// Notu sessizce düzeltir: baştaki/sondaki boşluklar kırpılır,
  /// [maxLength] karakterden uzunsa kısaltılır.
  static String cleanText(String raw) {
    final text = raw.trim();
    final chars = text.runes.toList();
    if (chars.length <= maxLength) return text;
    return String.fromCharCodes(chars.take(maxLength)).trimRight();
  }

  /// users/{uid}/notes/{itemId} belgesi. Kimlik belgenin adıdır, haritada
  /// tutulmaz. Tarih milisaniye (LibraryEntry ile aynı).
  Map<String, dynamic> toMap() => {
        'text': text,
        'hasSpoiler': hasSpoiler,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory UserNote.fromMap(String itemId, Map<String, dynamic> map) {
    final ms = map['updatedAt'];
    return UserNote(
      itemId: itemId,
      text: map['text'] as String? ?? '',
      hasSpoiler: map['hasSpoiler'] as bool? ?? false,
      updatedAt:
          ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null,
    );
  }
}
