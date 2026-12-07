import 'dart:async';
import 'dart:convert';

import 'package:dima_lost_property/main.dart';
import 'package:dima_lost_property/providers/case_state.dart';
import 'package:dima_lost_property/repositories/cases_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response signedIn(String email) => http.Response(
  jsonEncode({
    'token': 'token:$email',
    'user': {'email': email, 'role': 'passenger'},
  }),
  200,
  headers: {'content-type': 'application/json'},
);

const firstEmail = 'first@example.test';
const secondEmail = 'second@example.test';

void main() {
  test(
    'sign-out clears the local session while revocation is pending',
    () async {
      final logout = Completer<http.Response>();
      final api = CasesApi(
        MockClient((request) async {
          if (request.url.path == '/auth/login') {
            return signedIn(
              (jsonDecode(request.body) as Map)['email'] as String,
            );
          }
          expect(request.headers['authorization'], 'Bearer token:$firstEmail');
          return logout.future;
        }),
        Uri.parse('https://test.invalid'),
      );
      final container = ProviderContainer.test(
        overrides: [apiProvider.overrideWithValue(api)],
      );
      final session = container.read(sessionProvider.notifier);
      await session.signIn(firstEmail, 'fixture');

      final signOut = session.signOut();
      final activeDuringRevocation = container.read(sessionProvider).value;
      logout.complete(http.Response('{"detail":"Expired"}', 401));
      await signOut;
      expect(activeDuringRevocation, isNull);
      expect(container.read(sessionProvider).value, isNull);
      expect(container.read(sessionProvider).hasError, isFalse);
    },
  );

  test('sign-out succeeds locally when the network is unavailable', () async {
    final api = CasesApi(
      MockClient((request) async {
        if (request.url.path == '/auth/login') return signedIn(firstEmail);
        throw http.ClientException('offline');
      }),
      Uri.parse('https://test.invalid'),
    );
    final container = ProviderContainer.test(
      overrides: [apiProvider.overrideWithValue(api)],
    );
    final session = container.read(sessionProvider.notifier);
    await session.signIn(firstEmail, 'fixture');
    await session.signOut();
    expect(container.read(sessionProvider).value, isNull);
    expect(container.read(sessionProvider).hasError, isFalse);
  });

  test('an authenticated 401 clears the session and explains expiry', () async {
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(
          MockClient((request) async {
            if (request.url.path == '/auth/login') return signedIn(firstEmail);
            expect(
              request.headers['authorization'],
              'Bearer token:$firstEmail',
            );
            return http.Response('{"detail":"Expired"}', 401);
          }),
        ),
      ],
    );
    final session = container.read(sessionProvider.notifier);
    await session.signIn(firstEmail, 'fixture');

    await expectLater(
      container.read(apiProvider).journeys('token:$firstEmail'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
    final current = container.read(sessionProvider);
    expect(current.value, isNull);
    expect(
      current.error,
      isA<ApiException>().having(
        (error) => error.message,
        'message',
        'Your session expired. Sign in again.',
      ),
    );
  });

  test(
    'invalid credentials keep the login error instead of expiry notice',
    () async {
      final container = ProviderContainer.test(
        overrides: [
          apiClientProvider.overrideWithValue(
            MockClient((request) async {
              expect(request.url.path, '/auth/login');
              return http.Response(
                '{"detail":"Invalid email or password."}',
                401,
              );
            }),
          ),
        ],
      );
      await container
          .read(sessionProvider.notifier)
          .signIn(firstEmail, 'incorrect');
      final current = container.read(sessionProvider);
      expect(current.value, isNull);
      expect(
        current.error,
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'Invalid email or password.',
        ),
      );
    },
  );

  testWidgets('session expiry dismisses protected details and dialogs', (
    tester,
  ) async {
    final detail = Completer<http.Response>();
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(
            MockClient(
              (request) async => switch (request.url.path) {
                '/auth/login' => signedIn(firstEmail),
                '/reports/case-1' => detail.future,
                '/reports' => http.Response(
                  jsonEncode([
                    {
                      'id': 'case-1',
                      'description': 'Blue backpack',
                      'category': 'bag',
                      'journey_id': 'demo-01',
                      'occurred_at': '2026-01-03T14:00:00Z',
                      'status': 'open',
                    },
                  ]),
                  200,
                ),
                '/journeys' => http.Response('[]', 200),
                _ => http.Response(
                  '{"status":"not_loaded","journey_ids":[]}',
                  200,
                ),
              },
            ),
          ),
        ],
        child: const LostPropertyApp(),
      ),
    );
    await tester.enterText(find.byKey(const Key('email')), firstEmail);
    await tester.enterText(find.byKey(const Key('password')), 'fixture');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My cases'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blue backpack'));
    await tester.pump();
    expect(find.text('Case details'), findsOneWidget);
    showDialog<void>(
      context: tester.element(find.byType(RoleHome)),
      builder: (_) => const AlertDialog(title: Text('Protected dialog')),
    );
    await tester.pump();
    detail.complete(http.Response('{"detail":"Expired"}', 401));
    await tester.pumpAndSettle();
    expect(find.text('Your session expired. Sign in again.'), findsOneWidget);
    expect(find.text('Case details'), findsNothing);
    expect(find.text('Protected dialog'), findsNothing);
  });

  test('a late 401 cannot clear a newer session', () async {
    final lateResponse = Completer<http.Response>();
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWithValue(
          MockClient((request) async {
            switch (request.url.path) {
              case '/auth/login':
                return signedIn(
                  (jsonDecode(request.body) as Map)['email'] as String,
                );
              case '/auth/logout':
                return http.Response('', 204);
              case '/journeys':
                expect(
                  request.headers['authorization'],
                  'Bearer token:$firstEmail',
                );
                return lateResponse.future;
              default:
                throw StateError('Unexpected URL ${request.url.path}');
            }
          }),
        ),
      ],
    );
    final session = container.read(sessionProvider.notifier);
    await session.signIn(firstEmail, 'fixture');
    final abandonedRequest = container
        .read(apiProvider)
        .journeys('token:$firstEmail');
    final oldRequestFailed = expectLater(
      abandonedRequest,
      throwsA(isA<ApiException>()),
    );
    await session.signOut();
    await session.signIn(secondEmail, 'fixture');
    lateResponse.complete(http.Response('{"detail":"Expired"}', 401));
    await oldRequestFailed;
    expect(container.read(sessionProvider).value?.email, secondEmail);
    expect(container.read(sessionProvider).hasError, isFalse);
  });
}
