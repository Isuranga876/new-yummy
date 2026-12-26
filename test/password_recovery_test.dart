import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:newyummy/services/password_recovery.dart';
import 'package:newyummy/services/auth_service.dart';
import 'package:newyummy/providers/auth_provider.dart';
import 'package:newyummy/models/salesman.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MemoryStorage implements GotrueAsyncStorage {
  final items = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => items[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    items[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    items.remove(key);
  }
}

class TestAuth extends AuthService {
  TestAuth(this.client, this.profile);
  final SupabaseClient client;
  final ProfileModel profile;
  @override
  Future<AuthResponse> signInWithEmailPassword({
    required String email,
    required String password,
  }) => client.auth.signInWithPassword(email: email, password: password);
  @override
  Future<ProfileModel?> getCurrentUserProfile() async =>
      client.auth.currentUser?.id == profile.id ? profile : null;
}

void main() {
  test('Reject unrelated and expired links before exchanging a code', () async {
    final flow = PasswordRecovery();
    await flow.handleLink(Uri.parse('other://auth/reset?code=ignored'));
    expect(flow.value, RecoveryStep.idle);
    await flow.handleLink(
      Uri.parse('${PasswordRecovery.callback}?error=otp_expired'),
    );
    expect(flow.value, RecoveryStep.expired);
    await expectLater(flow.update(''), throwsStateError);
  });
  for (final role in ['admin', 'salesman']) {
    test('Local Supabase PKCE reset and login for $role', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final email = '$role@example.invalid';
      final user = {
        'id': role,
        'email': email,
        'aud': 'authenticated',
        'created_at': DateTime.now().toIso8601String(),
        'app_metadata': {},
        'user_metadata': {},
      };
      final session = {
        'user': user,
        'access_token': 'local.test.only',
        'token_type': 'bearer',
        'expires_in': 3600,
        'refresh_token': 'local',
      };
      String? saved;
      final requests = <String>[];
      server.listen((req) async {
        final path = req.uri.pathSegments.last;
        requests.add(path);
        final raw = await utf8.decoder.bind(req).join();
        final body = raw.isEmpty ? {} : jsonDecode(raw);
        Object response = {};
        if (path == 'recover') {
          expect(
            req.uri.queryParameters['redirect_to'],
            PasswordRecovery.callback,
          );
          expect(body['code_challenge'], isNotEmpty);
          expect(body['email'], email);
        } else if (path == 'token') {
          if (req.uri.queryParameters['grant_type'] == 'pkce') {
            expect(body['code_verifier'], isNotEmpty);
          } else {
            expect(body['password'], saved);
            expect(body['email'], email);
          }
          response = session;
        } else if (path == 'user') {
          expect(req.method, 'PUT');
          saved = body['password'];
          response = user;
        }
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(response));
        await req.response.close();
      });
      final storage = MemoryStorage();
      SupabaseClient local() {
        final c = SupabaseClient(
          'http://127.0.0.1:${server.port}',
          'local',
          authOptions: AuthClientOptions(
            autoRefreshToken: false,
            authFlowType: AuthFlowType.pkce,
            pkceAsyncStorage: storage,
          ),
        );
        addTearDown(c.dispose);
        return c;
      }

      await PasswordRecovery(client: local()).request(email);
      final flow = PasswordRecovery(client: local());
      await flow.handleLink(
        Uri.parse('${PasswordRecovery.callback}?code=local'),
      );
      expect(flow.value, RecoveryStep.reset);
      final generated = DateTime.now().microsecondsSinceEpoch.toString();
      await flow.update(generated);
      expect(saved, generated);
      expect(flow.value, RecoveryStep.complete);
      final provider = AuthProvider(
        authService: TestAuth(
          local(),
          ProfileModel(id: role, role: role, fullName: role),
        ),
      );
      expect(await provider.login(email: email, password: generated), isTrue);
      expect(provider.isAdmin, role == 'admin');
      expect(provider.isSalesman, role == 'salesman');
      expect(
        requests,
        containsAllInOrder(['recover', 'token', 'user', 'token']),
      );
    });
  }
}
