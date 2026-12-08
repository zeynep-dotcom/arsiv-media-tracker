import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:arsiv_app/core/config/env.dart';

/// Giriş/kayıt sırasında ekranda gösterilecek Türkçe hata.
class AuthException implements Exception {
  const AuthException(this.message, {this.code});

  final String message;

  /// Firebase hata kodu (ör. "weak-password"); testler ve kayıt için.
  final String? code;

  @override
  String toString() => message;
}

/// Firebase Authentication ve kullanıcı belgesi (users/{uid}) işlemleri.
/// Ekranlar Firebase'i doğrudan değil, bu sınıfı kullanır.
/// Testlerde [auth] ve [firestore] sahteleriyle değiştirilebilir.
class AuthService {
  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    http.Client? httpClient,
    this.resetMailUri,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _http = httpClient ?? http.Client();

  /// Uygulamanın kullandığı tek örnek; ilk erişimde oluşturulur.
  static AuthService instance = AuthService(resetMailUri: Env.resetMailUri);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final http.Client _http;

  /// Logolu şifre sıfırlama e-postasını gönderen sunucu (email_worker/).
  /// null ise Firebase'in kendi e-postası kullanılır.
  final Uri? resetMailUri;

  /// Oturum açılınca kullanıcı, kapanınca null gelir (AuthGate dinler).
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  /// Hesap açar, adı profile yazar ve users/{uid} belgesini oluşturur.
  /// Belge yazılamazsa yarım kalmasın diye hesap geri silinir.
  Future<User> register(String name, String email, String password) async {
    final UserCredential credential;
    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw _toAuthException(e);
    }

    final user = credential.user!;
    try {
      await user.updateDisplayName(name.trim());
      await _firestore.collection('users').doc(user.uid).set({
        'name': name.trim(),
        'email': email.trim(),
        'createdAt': FieldValue.serverTimestamp(),
        'plan': 'free',
      });
    } catch (e) {
      debugPrint('[Auth] users/${user.uid} yazılamadı · $e');
      await user.delete();
      final code = e is FirebaseException ? e.code : 'unknown';
      throw AuthException(messageFor(code), code: code);
    }
    return user;
  }

  Future<User> login(String email, String password) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return credential.user!;
    } on FirebaseAuthException catch (e) {
      throw _toAuthException(e);
    }
  }

  Future<void> logout() => _auth.signOut();

  /// Şifre sıfırlama e-postası gönderir. Önce ARŞİV'in logolu e-postası
  /// ([resetMailUri]) denenir; sunucuya ulaşılamazsa ya da sunucu
  /// gönderemezse Firebase'in kendi (Türkçe, logosuz) e-postası gider.
  Future<void> sendPasswordReset(String email) async {
    final trimmed = email.trim();
    final uri = resetMailUri;
    if (uri != null && await _sendBrandedReset(uri, trimmed)) return;
    try {
      await _auth.sendPasswordResetEmail(email: trimmed);
    } on FirebaseAuthException catch (e) {
      throw _toAuthException(e);
    }
  }

  /// true → sunucu gönderdi. false → Firebase'e dönülmeli.
  /// Kullanıcının düzeltebileceği hatalarda Türkçe [AuthException] atar.
  Future<bool> _sendBrandedReset(Uri uri, String email) async {
    final http.Response res;
    try {
      res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[Auth] e-posta sunucusuna ulaşılamadı · $e');
      return false;
    }
    if (res.statusCode == 200) return true;

    final code = switch (res.statusCode) {
      400 => _serverError(res.body),
      429 => 'too-many-requests',
      _ => null,
    };
    if (code == 'invalid-email' ||
        code == 'missing-email' ||
        code == 'too-many-requests') {
      throw AuthException(messageFor(code!), code: code);
    }
    debugPrint('[Auth] e-posta sunucusu ${res.statusCode} · Firebase deneniyor');
    return false;
  }

  static String? _serverError(String body) {
    try {
      final data = jsonDecode(body);
      return data is Map ? data['error'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  /// Kullanıcının kütüphane koleksiyonu: users/{uid}/library.
  CollectionReference<Map<String, dynamic>> libraryOf(String uid) =>
      _firestore.collection('users').doc(uid).collection('library');

  /// Kullanıcının koleksiyonları: users/{uid}/collections.
  CollectionReference<Map<String, dynamic>> collectionsOf(String uid) =>
      _firestore.collection('users').doc(uid).collection('collections');

  /// users/{uid} belgesindeki üyelik planı ("free" ya da "premium").
  Future<String> fetchPlan() async {
    final user = _auth.currentUser;
    if (user == null) return 'free';
    final doc = await _firestore.collection('users').doc(user.uid).get();
    return doc.data()?['plan'] as String? ?? 'free';
  }

  /// Kullanıcı belgesi: users/{uid} (tür tercihleri burada tutulur).
  DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      _firestore.collection('users').doc(uid);

  AuthException _toAuthException(FirebaseException e) =>
      AuthException(messageFor(e.code), code: e.code);

  /// Firebase hata kodlarının Türkçe karşılıkları (Ahmet'in tablosu).
  static String messageFor(String code) => switch (code) {
        'invalid-credential' || 'wrong-password' => 'E-posta veya şifre hatalı.',
        'user-not-found' => 'Bu e-postayla kayıtlı bir hesap bulunamadı.',
        'email-already-in-use' => 'Bu e-postayla zaten bir hesap var.',
        'weak-password' => 'Şifre en az 6 karakter olmalı.',
        'invalid-email' => 'Geçerli bir e-posta adresi gir.',
        'missing-email' => 'E-posta adresi boş olamaz.',
        'missing-password' => 'Şifre boş olamaz.',
        'user-disabled' => 'Bu hesap devre dışı bırakılmış.',
        'too-many-requests' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
        'network-request-failed' => 'İnternet bağlantısı yok.',
        'permission-denied' => 'Hesap bilgileri kaydedilemedi.',
        _ => 'Bir hata oluştu. Lütfen tekrar dene.',
      };
}
