import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:my_app/features/auth/presentation/controllers/auth_controller.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockAuthResponse extends Mock implements AuthResponse {}

class MockGoogleAuthClient extends Mock implements GoogleAuthClient {}

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockGoogleAuthentication extends Mock
    implements GoogleSignInAuthentication {}

void main() {
  test(
    'native Google failure logs only status and preserves exception',
    () async {
      final googleSignIn = MockGoogleSignIn();
      final error = PlatformException(
        code: 'sign_in_failed',
        message: 'a.b: 10: sensitive-message',
        details: {'id_token': 'sensitive-token'},
      );
      when(() => googleSignIn.signIn()).thenThrow(error);
      final logs = <String?>[];
      final originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) => logs.add(message);
      addTearDown(() => debugPrint = originalDebugPrint);

      await expectLater(
        NativeGoogleAuthClient(googleSignIn: googleSignIn).authenticate(),
        throwsA(same(error)),
      );
      expect(logs, [
        'Google sign-in native failure: code=sign_in_failed, Android status=10',
      ]);
    },
  );

  late MockSupabaseClient mockSupabaseClient;
  late MockGoTrueClient mockGoTrueClient;
  late MockGoogleAuthClient mockGoogleAuthClient;
  late AuthController authController;

  setUp(() {
    mockSupabaseClient = MockSupabaseClient();
    mockGoTrueClient = MockGoTrueClient();
    mockGoogleAuthClient = MockGoogleAuthClient();

    when(() => mockSupabaseClient.auth).thenReturn(mockGoTrueClient);
    when(() => mockGoogleAuthClient.signOut()).thenAnswer((_) async {});

    authController = AuthController(
      supabase: mockSupabaseClient,
      googleAuthClient: mockGoogleAuthClient,
    );
  });

  test(
    'Google token rejection logs safe reason and preserves exception',
    () async {
      final authentication = MockGoogleAuthentication();
      when(() => authentication.idToken).thenReturn('sensitive-id-token');
      when(
        () => authentication.accessToken,
      ).thenReturn('sensitive-access-token');
      when(
        () => mockGoogleAuthClient.authenticate(),
      ).thenAnswer((_) async => authentication);
      const error = AuthException(
        'Unacceptable audience: sensitive-id-token',
        statusCode: '400',
        code: 'bad_jwt',
      );
      when(
        () => mockGoTrueClient.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: 'sensitive-id-token',
          accessToken: 'sensitive-access-token',
        ),
      ).thenThrow(error);
      final logs = <String?>[];
      final originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) => logs.add(message);
      addTearDown(() => debugPrint = originalDebugPrint);

      await expectLater(
        authController.signInWithGoogle(),
        throwsA(same(error)),
      );

      expect(logs, [
        'Google sign-in Supabase failure: code=bad_jwt, status=400, reason=unacceptable_audience',
      ]);
    },
  );

  group('AuthController - signInWithEmail', () {
    test('successfully signs in with email and password', () async {
      // Arrange
      final mockResponse = MockAuthResponse();
      when(
        () => mockGoTrueClient.signInWithPassword(
          email: 'test@example.com',
          password: 'password123',
        ),
      ).thenAnswer((_) async => mockResponse);

      // Act
      final result = await authController.signInWithEmail(
        'test@example.com',
        'password123',
      );

      // Assert
      expect(result, equals(mockResponse));
      verify(
        () => mockGoTrueClient.signInWithPassword(
          email: 'test@example.com',
          password: 'password123',
        ),
      ).called(1);
    });

    test('rethrows exception on sign in failure', () async {
      // Arrange
      when(
        () => mockGoTrueClient.signInWithPassword(
          email: 'test@example.com',
          password: 'wrong',
        ),
      ).thenThrow(AuthException('Invalid login credentials'));

      // Act & Assert
      expect(
        () => authController.signInWithEmail('test@example.com', 'wrong'),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('AuthController - signUpWithEmail', () {
    test('successfully signs up with email and password', () async {
      // Arrange
      final mockResponse = MockAuthResponse();
      when(
        () => mockGoTrueClient.signUp(
          email: 'new@example.com',
          password: 'password123',
        ),
      ).thenAnswer((_) async => mockResponse);

      // Act
      final result = await authController.signUpWithEmail(
        'new@example.com',
        'password123',
      );

      // Assert
      expect(result, equals(mockResponse));
      verify(
        () => mockGoTrueClient.signUp(
          email: 'new@example.com',
          password: 'password123',
        ),
      ).called(1);
    });
  });

  group('AuthController - signOut', () {
    test('signs out successfully', () async {
      // Arrange
      when(() => mockGoTrueClient.signOut()).thenAnswer((_) async {});

      // Act
      await authController.signOut();

      // Assert
      verify(() => mockGoTrueClient.signOut()).called(1);
      verify(() => mockGoogleAuthClient.signOut()).called(1);
    });

    test('still signs out from Supabase when Google sign-out fails', () async {
      when(
        () => mockGoogleAuthClient.signOut(),
      ).thenThrow(Exception('No Google session'));
      when(() => mockGoTrueClient.signOut()).thenAnswer((_) async {});

      await authController.signOut();

      verify(() => mockGoTrueClient.signOut()).called(1);
    });
  });
}
