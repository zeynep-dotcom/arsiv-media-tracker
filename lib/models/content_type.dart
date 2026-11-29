/// Uygulamadaki dört içerik türü.
enum ContentType {
  film('Film', 'Filmler', 'dk'),
  tv('Dizi', 'Diziler', 'bölüm'),
  book('Kitap', 'Kitaplar', 'sayfa'),
  game('Oyun', 'Oyunlar', 'saat');

  const ContentType(this.label, this.plural, [this.unit = '']);
  final String label;
  final String plural;

  /// Uzunluk birimi: filmde "dk", dizide "bölüm", kitapta "sayfa", oyunda "saat".
  final String unit;
}
