import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:stadium_shared/stadium_shared.dart';

class AuthService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim().toLowerCase();

    if (cleanName.isEmpty) {
      throw ArgumentError('Name is required.');
    }

    if (!cleanEmail.contains('@')) {
      throw ArgumentError('A valid email is required.');
    }

    if (password.length < 6) {
      throw ArgumentError('Password must be at least 6 characters.');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw StateError('Account was created but user data is unavailable.');
    }

    try {
      await user.updateDisplayName(cleanName);

      final profile = UserModel(
        uid: user.uid,
        name: cleanName,
        email: cleanEmail,
      );

      await _firestore
          .collection(FirestoreCollections.users)
          .doc(user.uid)
          .set(profile.toFirestore());
    } catch (error) {
      // Do not leave an Auth account that cannot be used because its required
      // Firestore profile was not created. A newly-created user is still fresh
      // enough for Firebase Auth to delete in the normal registration flow.
      try {
        await user.delete();
      } catch (_) {
        await _auth.signOut();
        throw StateError(
          'Account creation succeeded, but profile setup failed and the '
          'account could not be rolled back. Contact support before retrying.',
        );
      }
      rethrow;
    }

    return credential;
  }

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
  }

  Future<void> signOut() {
    return _auth.signOut();
  }
}
