import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/android_reminder_backend.dart';
import 'package:utp_enfoque/reminder_service.dart';

// Run only on an isolated test installation with notification/exact-alarm permissions
// granted to the installed test APK. This test never connects to Supabase.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android schedules, delivers and cancels a real native reminder',
    (tester) async {
      await initializeDateFormatting('es_PE');
      final prefs = await SharedPreferences.getInstance();
      final service = ReminderService(prefs, AndroidReminderBackend());
      final plugin = FlutterLocalNotificationsPlugin();
      await service.initialize();
      expect(service.supported, isTrue);
      expect(
        service.access.notifications,
        isTrue,
        reason: 'Grant POST_NOTIFICATIONS to the test APK first.',
      );
      expect(
        service.access.exact,
        isTrue,
        reason: 'Allow SCHEDULE_EXACT_ALARM for the test APK first.',
      );
      await service.setOwner('android-smoke-test');
      try {
        final activity = Activity(
          id: Activity.newId(),
          title: 'Prueba real de recordatorio',
          course: courses.first,
          type: 'Tarea',
          priority: 'Alta',
          dueAt: DateTime.now().add(const Duration(minutes: 30, seconds: 12)),
          reminderMinutes: 30,
        );
        await service.synchronize('android-smoke-test', [activity]);
        expect(service.warning, isNull);
        final pending = await plugin.pendingNotificationRequests();
        expect(pending.length, 1);
        expect(jsonDecode(pending.single.payload!)['activity'], activity.id);
        await Future<void>.delayed(const Duration(seconds: 17));
        final delivered = await plugin.getActiveNotifications();
        expect(
          delivered.any(
            (n) => n.title == activity.title && n.body!.contains(courses.first),
          ),
          isTrue,
        );
        await service.synchronize('android-smoke-test', [
          activity.withCompleted(true),
        ]);
        expect(await plugin.pendingNotificationRequests(), isEmpty);
        expect(await plugin.getActiveNotifications(), isEmpty);
      } finally {
        await service.setOwner(null);
        service.dispose();
      }
    },
  );
}
