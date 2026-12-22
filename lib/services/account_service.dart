import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

enum SignInFailure { credentials, connection, disabled }

class SignInException implements Exception {
  const SignInException(this.failure);
  final SignInFailure failure;
}

/// Sign-in and role lookup. An interface so tests can run without Firebase.
abstract interface class AccountService {
  /// UID of the signed-in user, or null when signed out.
  Stream<String?> get uidChanges;

  /// The administrator-assigned role, or null if there is no profile.
  Future<String?> fetchRole(String uid);

  /// Throws [SignInException] on failure.
  Future<void> signIn(String email, String password);

  Future<void> signOut();
}

class FirebaseAccountService implements AccountService {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  @override
  Stream<String?> get uidChanges =>
      _auth.authStateChanges().map((user) => user?.uid);

  @override
  Future<String?> fetchRole(String uid) async {
    // Read from the server so a removed or changed profile is never served
    // from the offline cache.
    final profile = await _firestore
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.server));
    final role = profile.data()?['role'];
    return role is String ? role : null;
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (e) {
      throw SignInException(switch (e.code) {
        'network-request-failed' => SignInFailure.connection,
        'user-disabled' => SignInFailure.disabled,
        _ => SignInFailure.credentials,
      });
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
