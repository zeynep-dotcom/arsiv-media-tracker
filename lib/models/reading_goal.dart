import 'package:arsiv_app/models/content_type.dart';

/// Yıllık hedef: "2026'da 20 kitap". Her yıl için bir hedef vardır;
/// belge kimliği yıldır: users/{uid}/goals/{year}.
class ReadingGoal {
  ReadingGoal({required this.year, required this.type, required int target})
      : target = clampTarget(target);

  /// Hedef bu aralıkta olmalı (firestore.rules ile aynı).
  static const minTarget = 1;
  static const maxTarget = 500;

  final int year;

  /// Hangi tür sayılacak: kitap, film ya da oyun.
  final ContentType type;
  final int target;

  /// Hedefi sessizce [minTarget]–[maxTarget] aralığına sıkıştırır.
  static int clampTarget(int target) =>
      target.clamp(minTarget, maxTarget).toInt();

  Map<String, dynamic> toMap() => {
        'year': year,
        'type': type.name,
        'target': target,
      };

  /// [year] belgenin adından gelir; haritadaki yıl yalnızca kurallar için.
  factory ReadingGoal.fromMap(int year, Map<String, dynamic> map) =>
      ReadingGoal(
        year: year,
        type: ContentType.values.asNameMap()[map['type']] ?? ContentType.book,
        target: (map['target'] as num?)?.toInt() ?? minTarget,
      );
}
