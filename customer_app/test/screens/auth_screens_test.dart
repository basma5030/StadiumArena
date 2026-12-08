import 'package:customer_app/screens/sign_in_screen.dart';
import 'package:customer_app/screens/sign_up_screen.dart';
import 'package:customer_app/services/auth_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AuthService authService;

  setUp(() {
    authService = AuthService(
      auth: MockFirebaseAuth(),
      firestore: FakeFirebaseFirestore(),
    );
  });

  testWidgets('sign-in form validates required email and password', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SignInScreen(authService: authService)),
    );

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);
  });

  testWidgets('sign-up form validates name, email, password and confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SignUpScreen(authService: authService)),
    );

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(find.text('Name is required.'), findsOneWidget);
    expect(find.text('Email is required.'), findsOneWidget);
    expect(find.text('Password must be at least 6 characters.'), findsOneWidget);
    expect(find.text('Please confirm your password.'), findsOneWidget);
  });

  testWidgets('sign-up form creates an account and profile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SignUpScreen(authService: authService),
                  ),
                ),
                child: const Text('Open registration'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open registration'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('sign-up-name')), 'Test Customer');
    await tester.enterText(find.byKey(const Key('sign-up-email')), 'customer@example.com');
    await tester.enterText(find.byKey(const Key('sign-up-password')), '123456');
    await tester.enterText(find.byKey(const Key('sign-up-confirm-password')), '123456');
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(find.text('Open registration'), findsOneWidget);
    expect(authService.currentUser, isNotNull);
  });
}
