import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_store.dart';
import 'package:utp_enfoque/main.dart';
import 'package:yet_another_json_isolate/yet_another_json_isolate.dart';

// Keep JSON parsing in the widget test's fake event loop.
class _TestJson implements YAJsonIsolate {
  @override
  String? get debugName => null;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<dynamic> decode(String value) async => jsonDecode(value);
  @override
  Future<String> encode(Object? value) async => jsonEncode(value);
}

const firstUser = '11111111-1111-4111-8111-111111111111';
const secondUser = '22222222-2222-4222-8222-222222222222';

Map<String, dynamic> sessionFor(String userId) {
  String segment(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiry =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  return {
    'access_token':
        '${segment({'alg': 'HS256', 'typ': 'JWT'})}.${segment({'sub': userId, 'exp': expiry})}.test-signature',
    'token_type': 'bearer',
    'refresh_token': 'test-refresh-token',
    'expires_in': 3600,
    'user': {
      'id': userId,
      'email': 'student@example.test',
      'aud': 'authenticated',
      'app_metadata': {},
      'user_metadata': {},
      'created_at': '2026-11-19T00:00:00Z',
    },
  };
}

Future<SupabaseClient> testClient(
  Future<http.Response> Function(http.Request) handler,
) async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    authOptions: AuthClientOptions(
      autoRefreshToken: false,
      pkceAsyncStorage: SharedPreferencesGotrueAsyncStorage(),
    ),
    httpClient: MockClient(handler),
    isolate: _TestJson(),
  );
  await client.auth.setInitialSession(jsonEncode(sessionFor(firstUser)));
  return client;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'cloud requests use the signed-in owner and do not write the local dataset',
    () async {
      final requests = <http.Request>[];
      final activity = Activity(
        id: Activity.newId(),
        title: 'Entrega remota',
        course: courses.first,
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime(2027, 1, 1),
      );
      final client = await testClient((request) async {
        requests.add(request);
        return request.method == 'GET'
            ? http.Response(
                jsonEncode([activity.toJson()]),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              )
            : http.Response('', 201, request: request);
      });
      final preferences = await SharedPreferences.getInstance();
      final store = ActivityStore(preferences, client: client);
      await store.load();
      expect(store.loaded, isTrue);
      expect(requests.single.url.queryParameters['user_id'], 'eq.$firstUser');
      expect(await store.save(activity.withCompleted(true)), isTrue);
      final posted = jsonDecode(requests.last.body) as Map;
      expect(posted['user_id'], firstUser);
      expect(posted['completed'], isTrue);
      expect(preferences.getString(ActivityStore.storageKey), isNull);
      store.dispose();
      await client.dispose();
    },
  );

  test(
    'a store from a previous session cannot save as a different owner',
    () async {
      var requests = 0;
      final client = await testClient((request) async {
        requests++;
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      final preferences = await SharedPreferences.getInstance();
      final store = ActivityStore(preferences, client: client);
      await store.load();
      await client.auth.setInitialSession(jsonEncode(sessionFor(secondUser)));
      final activity = Activity(
        id: Activity.newId(),
        title: 'Entrega',
        course: courses.first,
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime(2027, 1, 1),
      );
      expect(await store.save(activity), isFalse);
      expect(requests, 1);
      expect(store.error, contains('sesión cambió'));
      store.dispose();
      await client.dispose();
    },
  );

  testWidgets('ending a session removes a previously opened activity detail', (
    tester,
  ) async {
    await initializeDateFormatting('es_PE');
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final activity = Activity(
      id: Activity.newId(),
      title: 'Actividad privada',
      course: courses.first,
      type: 'Tarea',
      priority: 'Alta',
      dueAt: DateTime(2027, 1, 1),
    );
    final client = await tester.runAsync(
      () => testClient((request) async {
        return http.Response(
          request.url.path.endsWith('/activities')
              ? jsonEncode([activity.toJson()])
              : '{}',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      EnfoqueApp(
        enableCoachmarks: false,
        manageAccountLifecycle: false,
        preferences: preferences,
        cloud: client!,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actividad privada'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de actividad'), findsOneWidget);
    await tester.runAsync(() => client.auth.signOut(scope: SignOutScope.local));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de actividad'), findsNothing);
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(client.dispose);
  });
}
