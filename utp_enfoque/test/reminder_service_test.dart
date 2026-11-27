import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_store.dart';
import 'package:utp_enfoque/reminder_service.dart';

import 'reminder_fakes.dart';

Activity task({
  String id = 'task-1',
  String title = 'Avance final',
  int reminder = 60,
  DateTime? due,
  bool completed = false,
}) => Activity(
  id: id,
  title: title,
  course: courses.first,
  type: 'Tarea',
  priority: 'Alta',
  dueAt: due ?? DateTime.utc(2027, 1, 5, 18),
  reminderMinutes: reminder,
  completed: completed,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2027, 1, 5, 10);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'a reminder has a stable native id, correct instant and account-specific payload',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend();
      final service = ReminderService(prefs, backend, now: () => now);
      await service.setOwner('student-a');
      await service.synchronize('student-a', [task()]);
      final id = backend.scheduled.keys.single;
      final notification = backend.scheduled[id]!;
      expect(notification.at, DateTime.utc(2027, 1, 5, 17));
      expect(notification.exact, isTrue);
      expect(ReminderTarget.decode(notification.payload)?.owner, 'student-a');
      expect(ReminderTarget.decode(notification.payload)?.activityId, 'task-1');
      await service.synchronize('student-a', [
        task(title: 'Avance corregido', reminder: 30),
      ]);
      expect(backend.scheduled.keys.single, id);
      expect(backend.scheduled[id]!.activity.title, 'Avance corregido');
      expect(backend.scheduled[id]!.at, DateTime.utc(2027, 1, 5, 17, 30));
      expect(service.warning, isNull);
      service.dispose();
    },
  );

  test(
    'saving, completing, undoing and deleting synchronize the persisted activity with its alarm',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend();
      final service = ReminderService(prefs, backend, now: () => now);
      await service.setOwner('local');
      final store = ActivityStore(prefs, reminders: service);
      await store.load();
      final activity = task();
      expect(await store.save(activity), isTrue);
      final id = backend.scheduled.keys.single;
      expect(await store.save(activity.withCompleted(true)), isTrue);
      expect(backend.scheduled, isEmpty);
      expect(backend.cancelled, contains(id));
      expect(await store.save(activity), isTrue);
      expect(backend.scheduled.keys.single, id);
      expect(await store.delete(activity), isTrue);
      expect(backend.scheduled, isEmpty);
      expect(store.activities, isEmpty);
      expect(jsonDecode(prefs.getString(ActivityStore.storageKey)!), isEmpty);
      store.dispose();
      service.dispose();
    },
  );

  test(
    'expired, completed and disabled reminders never become immediate backlog alerts',
    () async {
      final service = ReminderService(
        await SharedPreferences.getInstance(),
        FakeReminderBackend(),
        now: () => now,
      );
      final backend = service.backend as FakeReminderBackend;
      await service.setOwner('student');
      await service.synchronize('student', [
        task(id: 'late', due: now.add(const Duration(minutes: 30))),
        task(id: 'none', reminder: 0),
        task(id: 'done', completed: true),
      ]);
      expect(backend.scheduled, isEmpty);
      expect(service.warning, isNull);
      service.dispose();
    },
  );

  test(
    'permission denial preserves the task and granting access schedules it on reconciliation',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend()
        ..permissions = const ReminderAccess(
          notifications: false,
          exact: false,
        );
      final service = ReminderService(prefs, backend, now: () => now);
      await service.setOwner('local');
      final store = ActivityStore(prefs, reminders: service);
      await store.load();
      await service.requestAccess();
      expect(await store.save(task()), isTrue);
      expect(backend.permissionRequests, 1);
      expect(backend.scheduled, isEmpty);
      expect(store.reminderWarning, contains('Activa las notificaciones'));
      expect(store.activities.single.reminderMinutes, 60);
      backend.permissions = const ReminderAccess(
        notifications: true,
        exact: false,
      );
      await service.synchronize('local', store.activities);
      expect(backend.scheduled.values.single.exact, isFalse);
      expect(service.warning, contains('avisos puntuales'));
      backend.permissions = const ReminderAccess(
        notifications: true,
        exact: true,
      );
      await service.synchronize('local', store.activities);
      expect(backend.scheduled.values.single.exact, isTrue);
      expect(service.warning, isNull);
      store.dispose();
      service.dispose();
    },
  );

  test(
    'a platform failure is reported without presenting a saved task as unsaved',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend()..failScheduling = true;
      final service = ReminderService(prefs, backend, now: () => now);
      await service.setOwner('local');
      final store = ActivityStore(prefs, reminders: service);
      await store.load();
      expect(await store.save(task()), isTrue);
      expect(store.activities.single.title, 'Avance final');
      expect(store.error, isNull);
      expect(store.reminderWarning, contains('No pudimos actualizar'));
      backend.failScheduling = false;
      await service.synchronize('local', store.activities);
      expect(backend.scheduled.length, 1);
      store.dispose();
      service.dispose();
    },
  );

  test(
    'switching accounts during a delayed schedule cancels every old alarm',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend()
        ..scheduleGate = Completer<void>()
        ..scheduleStarted = Completer<void>();
      final service = ReminderService(prefs, backend, now: () => now);
      await service.setOwner('student-a');
      final first = service.synchronize('student-a', [task()]);
      await backend.scheduleStarted!.future;
      final switchOwner = service.setOwner('student-b');
      final second = service.synchronize('student-b', [task(id: 'other')]);
      backend.scheduleGate!.complete();
      await Future.wait([first, switchOwner, second]);
      expect(backend.scheduled.length, 1);
      expect(
        ReminderTarget.decode(backend.scheduled.values.single.payload)?.owner,
        'student-b',
      );
      await service.setOwner(null);
      expect(backend.scheduled, isEmpty);
      expect(prefs.getString(ReminderService.ownerKey), isNull);
      service.dispose();
    },
  );

  test(
    'reopening preserves existing alarms for the same account and reuses their identifiers',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final backend = FakeReminderBackend();
      final first = ReminderService(prefs, backend, now: () => now);
      await first.setOwner('student');
      await first.synchronize('student', [task()]);
      final id = backend.scheduled.keys.single;
      final cancellations = backend.cancelAllCount;
      first.dispose();
      final next = ReminderService(prefs, backend, now: () => now);
      await next.setOwner('student');
      expect(backend.scheduled.keys.single, id);
      expect(backend.cancelAllCount, cancellations);
      await next.synchronize('student', [task()]);
      expect(backend.scheduled.keys.single, id);
      backend.tap?.call('not json');
      expect(next.pendingOpen, isNull);
      backend.tap?.call(const ReminderTarget('student', 'task-1').encode());
      expect(next.takeOpen()?.activityId, 'task-1');
      expect(next.pendingOpen, isNull);
      next.dispose();
    },
  );
}
