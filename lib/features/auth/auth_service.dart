import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool _googleReady = false;

  // Paste the WEB client ID (client_type 3) from google-services.json, e.g.
  // '526948066723-xxxxxxxxxxxx.apps.googleusercontent.com'
  static const String _serverClientId =
      '526948066723-c5i5v8hjr42er4s9njjbd6j3d3pkl63a.apps.googleusercontent.com';
  User? get currentUser => _auth.currentUser;

  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
          email: email.trim(), password: password);
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth error: ${e.code} ${e.message}');
      throw AuthException(_friendly(e));
    }
  }

  Future<void> signUpWithEmail(
      String name, String email, String password) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(), password: password);
      await cred.user?.updateDisplayName(name.trim());
      await cred.user?.reload(); // so currentUser.displayName is up to date
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth error: ${e.code} ${e.message}');
      throw AuthException(_friendly(e));
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth error: ${e.code} ${e.message}');
      throw AuthException(_friendly(e));
    }
  }

  /// Returns false if the user closed the Google chooser.
  Future<bool> signInWithGoogle() async {
    if (_serverClientId.startsWith('PASTE_')) {
      throw AuthException('Google sign-in is not set up yet. Paste the Web '
          'client ID into auth_service.dart (see the setup steps).');
    }
    try {
      if (!_googleReady) {
        await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
        _googleReady = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw AuthException('Google sign-in failed. Please try again.');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await _auth.signInWithCredential(credential);
      return true;
    } on GoogleSignInException catch (e) {
      debugPrint('Google sign-in error: ${e.code} ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      throw AuthException(
          'Google sign-in failed. Check your connection and try again.');
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth error: ${e.code} ${e.message}');
      throw AuthException(_friendly(e));
    }
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await _auth.signOut();
  }

  String _friendly(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Try signing in.';
      case 'weak-password':
        return 'Password is too weak. Use at least 8 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled in Firebase yet.';
      case 'account-exists-with-different-credential':
        return 'This email is already registered with a different sign-in method.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}