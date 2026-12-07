import 'package:flutter/widgets.dart';

/// Bir rozet ve kullanıcının ona göre ilerlemesi (Hafta 8 · Abdulkadir).
/// Rozetler telefonda, kullanıcının kendi kayıtlarından hesaplanır.
class Achievement {
  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.progress,
    required this.unit,
    required this.icon,
  });

  /// Değişmeyen kimlik ("kitap-kurdu"); "bildirildi" bilgisi buna göre tutulur.
  final String id;

  /// Ekranda görünen ad: "Kitap Kurdu".
  final String title;

  /// Nasıl kazanılır: "10 kitabı tamamla."
  final String description;

  /// Açılması için gereken sayı.
  final int target;

  /// Kullanıcının şu anki sayısı (hedefi aşabilir).
  final int progress;

  /// İlerleme birimi: "kitap", "film", "puan".
  final String unit;

  final IconData icon;

  bool get unlocked => progress >= target;

  /// İlerleme çubuğu için 0-1.
  double get ratio => target <= 0 ? 1 : (progress / target).clamp(0, 1).toDouble();

  /// "7 / 10 kitap"; hedef aşılmışsa "10 / 10 kitap".
  String get progressLabel =>
      '${progress > target ? target : progress} / $target $unit';
}