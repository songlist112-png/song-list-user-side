import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_app/core/constants/env.dart';
import 'package:my_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CapturingGoogleAuthClient extends NativeGoogleAuthClient {
  GoogleSignInAuthentication? authentication;

  @override
  Future<GoogleSignInAuthentication?> authenticate() async {
    authentication = await super.authenticate();
    if (authentication != null) {
      debugPrint('PASS: native Google authentication completed.');
    }
    return authentication;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real Google login creates a Supabase session', (tester) async {
    expect(
      Env.missingRequiredKeys,
      isEmpty,
      reason: 'Supply --dart-define-from-file=dart_defines.local.json',
    );
    final client = SupabaseClient(
      Env.supabaseUrl,
      Env.supabaseAnonKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final google = CapturingGoogleAuthClient();
    addTearDown(() async {
      try {
        if (client.auth.currentSession != null) {
          await client.auth.signOut(scope: SignOutScope.local);
        }
      } finally {
        await client.dispose();
      }
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Google login test: select account on phone'),
          ),
        ),
      ),
    );

    await tester.runAsync(() async {
      debugPrint('Starting real Google login; select account on phone.');
      try {
        final signedIn = await AuthController(
          supabase: client,
          googleAuthClient: google,
        ).signInWithGoogle().timeout(const Duration(minutes: 2));
        expect(signedIn, isTrue, reason: 'Google account selection cancelled');
        expect(client.auth.currentSession, isNotNull);
        expect(client.auth.currentUser, isNotNull);
        debugPrint('PASS: real Google login and Supabase session verified.');
      } on PlatformException catch (error) {
        fail(
          'Native Google login rejected: code=${error.code}. '
          'See token-safe native status diagnostic.',
        );
      } on AuthException catch (error) {
        var message = error.message;
        for (final token in [
          google.authentication?.idToken,
          google.authentication?.accessToken,
        ]) {
          if (token != null && token.isNotEmpty) {
            message = message.replaceAll(token, '[redacted]');
          }
        }
        message = message.replaceAll(
          RegExp(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}'),
          '[email]',
        );
        fail(
          'Supabase rejected Google login: code=${error.code}, '
          'status=${error.statusCode}, message=$message',
        );
      } on Exception catch (error) {
        fail('Google login failed: ${error.runtimeType}');
      }
    });
  });
}
