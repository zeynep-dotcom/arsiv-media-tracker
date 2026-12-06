import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:arsiv_app/models/user_note.dart';
import 'package:arsiv_app/services/save_errors.dart';

/// Kullanıcının içeriklere yazdığı notlar (Detay › "Notum").
///
/// CollectionStore ile aynı kalıp: oturum açılınca (AuthGate [start] çağırır)
/// users/{uid}/notes dinlenir; her değişiklik önce bellekte yapılır, sonra
/// Firestore'a yazılır. Oturum yokken yalnızca bellekte tutar. Firestore bir
/// yazmayı reddederse "Kaydedilemedi. Tekrar dene." çıkar.
///
/// Kurallar:
/// - Her içerik için en fazla bir not vardır (belge kimliği = içerik kimliği).
/// - Boş not kaydedilmez; boş metinle [save] notu siler.
/// - 1000 karakterden uzun not sessizce kısaltılır.
/// - Kütüphaneden silinen içeriğin notu da silinir (LibraryStore çağırır).
/// - Başka kullanıcı notu göremez (firestore.rules).
class NoteStore extends ChangeNotifier {
  NoteStore._();

  static final NoteStore instance = NoteStore._();

  final Map<String, UserNote> _notes = {};

  String? _uid;
  CollectionReference<Map<String, dynamic>>? _collection;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  /// [uid] kullanıcısının notlarını [collection]'dan yükler ve dinler.
  /// İlk liste geldiğinde tamamlanır. Aynı kullanıcı için tekrar çağrılırsa
  /// bir şey yapmaz.
  Future<void> start(
    String uid,
    CollectionReference<Map<String, dynamic>> collection,
  ) {
    if (_uid == uid) return Future.value();
    stop();
    _uid = uid;
    _collection = collection;

    final firstLoad = Completer<void>();
    _subscription = collection.snapshots().listen(
      (snapshot) {
        _notes
          ..clear()
          ..addEntries(snapshot.docs.map(_fromDoc).nonNulls);
        notifyListeners();
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
      onError: (Object e) {
        debugPrint('[Not] users/$uid/notes okunamadı · $e');
        if (!firstLoad.isCompleted) firstLoad.complete();
      },
    );
    return firstLoad.future;
  }

  /// Dinlemeyi bırakır ve bellekteki notları boşaltır (çıkışta).
  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _collection = null;
    _uid = null;
    _notes.clear();
    notifyListeners();
  }

  /// Bozuk ya da boş bir belge tüm listeyi düşürmesin diye atlanır.
  static MapEntry<String, UserNote>? _fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    try {
      final note = UserNote.fromMap(doc.id, doc.data());
      return note.text.isEmpty ? null : MapEntry(doc.id, note);
    } catch (e) {
      debugPrint('[Not] ${doc.id} okunamadı · $e');
      return null;
    }
  }

  /// [itemId] içeriğinin notu; yoksa null.
  UserNote? get(String itemId) => _notes[itemId];

  /// Notu kaydeder ya da günceller. Metin boşsa notu siler.
  void save(String itemId, String text, {bool hasSpoiler = false}) {
    final note =
        UserNote(itemId: itemId, text: text, hasSpoiler: hasSpoiler);
    if (note.text.isEmpty) {
      delete(itemId);
      return;
    }
    _notes[itemId] = note;
    _write(itemId, (doc) => doc.set(note.toMap()));
    notifyListeners();
  }

  /// Notu siler; not yoksa bir şey yapmaz.
  void delete(String itemId) {
    if (_notes.remove(itemId) == null) return;
    _write(itemId, (doc) => doc.delete());
    notifyListeners();
  }

  /// Testler için bütün notları bellekten siler.
  @visibleForTesting
  void clear() {
    _notes.clear();
    notifyListeners();
  }

  /// Oturum varsa users/{uid}/notes/{itemId} belgesine yazar; reddedilirse
  /// ortak uyarıyı gösterir. Oturum yoksa yalnızca bellekte kalır.
  void _write(
    String itemId,
    Future<void> Function(DocumentReference<Map<String, dynamic>> doc) op,
  ) {
    final ref = _collection;
    if (ref == null) return;
    op(ref.doc(itemId))
        .catchError((Object e) => SaveErrors.report('Not $itemId', e));
  }
}
