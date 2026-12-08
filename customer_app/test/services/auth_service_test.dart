import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:customer_app/services/auth_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stadium_shared/stadium_shared.dart';

class RecordingMockFirebaseAuth extends MockFirebaseAuth {
  RecordingMockFirebaseAuth({super.mockUser});

  String? lastSignInEmail;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    lastSignInEmail = email;

    return super.signInWithEmailAndPassword(email: email, password: password);
  }
}

void main() {
  group('AuthService', () {
    late MockFirebaseAuth auth;
    late FakeFirebaseFirestore firestore;
    late AuthService service;

    setUp(() {
      auth = MockFirebaseAuth();
      firestore = FakeFirebaseFirestore();

      service = AuthService(auth: auth, firestore: firestore);
    });

    group('register', () {
      test('creates an authentication account and Firestore profile', () async {
        final credential = await service.register(
          name: 'Basma Mohamed',
          email: 'basma@example.com',
          password: '123456',
        );

        expect(credential.user, isNotNull);
        expect(credential.user!.email, 'basma@example.com');
        expect(credential.user!.displayName, 'Basma Mohamed');

        final profile = await firestore
            .collection(FirestoreCollections.users)
            .doc(credential.user!.uid)
            .get();

        expect(profile.exists, isTrue);
        expect(profile.data()!['uid'], credential.user!.uid);
        expect(profile.data()!['name'], 'Basma Mohamed');
        expect(profile.data()!['email'], 'basma@example.com');
        expect(profile.data()!['createdAt'], isA<Timestamp>());
        expect(profile.data()!['updatedAt'], isA<Timestamp>());
      });

      test('trims name and normalizes email to lowercase before saving', () async {
        final credential = await service.register(
          name: '  Basma Mohamed  ',
          email: '  Basma@Example.COM  ',
          password: '123456',
        );

        expect(credential.user!.email, 'basma@example.com');
        expect(credential.user!.displayName, 'Basma Mohamed');

        final profile = await firestore
            .collection(FirestoreCollections.users)
            .doc(credential.user!.uid)
            .get();

        expect(profile.data()!['name'], 'Basma Mohamed');
        expect(profile.data()!['email'], 'basma@example.com');
      });

      test('rejects an empty name', () async {
        await expectLater(
          service.register(
            name: '   ',
            email: 'basma@example.com',
            password: '123456',
          ),
          throwsArgumentError,
        );

        expect(auth.currentUser, isNull);
      });

      test('rejects an invalid email', () async {
        await expectLater(
          service.register(
            name: 'Basma',
            email: 'invalid-email',
            password: '123456',
          ),
          throwsArgumentError,
        );

        expect(auth.currentUser, isNull);
      });

      test('rejects a password shorter than six characters', () async {
        await expectLater(
          service.register(
            name: 'Basma',
            email: 'basma@example.com',
            password: '12345',
          ),
          throwsArgumentError,
        );

        expect(auth.currentUser, isNull);
      });
    });

    group('signIn', () {
      test('trims and lowercases the email before sign-in', () async {
        final recordingAuth = RecordingMockFirebaseAuth(
          mockUser: MockUser(uid: 'test-user-1', email: 'basma@example.com'),
        );

        auth = recordingAuth;
        service = AuthService(auth: auth, firestore: firestore);

        final credential = await service.signIn(
          email: '  Basma@Example.COM  ',
          password: '123456',
        );

        expect(recordingAuth.lastSignInEmail, 'basma@example.com');
        expect(credential.user, isNotNull);
        expect(credential.user!.email, 'basma@example.com');
        expect(service.currentUser, isNotNull);
      });
    });

    group('signOut', () {
      test('signs out the current user', () async {
        auth = MockFirebaseAuth(signedIn: true);

        service = AuthService(auth: auth, firestore: firestore);

        expect(service.currentUser, isNotNull);

        await service.signOut();

        expect(service.currentUser, isNull);
      });
    });

    group('currentUser', () {
      test('returns null when no user is signed in', () {
        expect(service.currentUser, isNull);
      });
    });

    group('authStateChanges', () {
      test('emits the current authentication state', () async {
        await expectLater(service.authStateChanges, emitsInOrder([isNull]));
      });

      test('emits states when the user signs in and out', () async {
        final stateAuth = MockFirebaseAuth(
          mockUser: MockUser(
            uid: 'auth-state-user',
            email: 'basma@example.com',
          ),
        );

        final stateService = AuthService(auth: stateAuth, firestore: firestore);

        final expectation = expectLater(
          stateService.authStateChanges,
          emitsInOrder([
            isNull,
            predicate<User?>((user) => user?.uid == 'auth-state-user'),
            isNull,
          ]),
        );

        await stateAuth.signInWithEmailAndPassword(
          email: 'basma@example.com',
          password: '123456',
        );

        await stateAuth.signOut();

        await expectation;
      });
    });
  });
}
