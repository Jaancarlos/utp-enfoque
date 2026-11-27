import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/activity_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'a saved activity and completion survive reopening the local store',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final first = ActivityStore(preferences);
      await first.load();
      final activity = Activity(
        id: Activity.newId(),
        title: 'Avance',
        course: 'IHM',
        type: 'Tarea',
        priority: 'Alta',
        dueAt: DateTime(2027, 1, 12, 23, 59),
      );
      expect(await first.save(activity), isTrue);
      expect(await first.save(activity.withCompleted(true)), isTrue);
      final reopened = ActivityStore(preferences);
      await reopened.load();
      expect(reopened.activities.single.completed, isTrue);
      expect(reopened.activities.single.dueAt, activity.dueAt);
      expect(await reopened.save(activity), isTrue);
      expect(reopened.activities, hasLength(1));
      expect(reopened.activities.single.completed, isFalse);
      first.dispose();
      reopened.dispose();
    },
  );

  test(
    'a malformed saved list reports an error and preserves stored data',
    () async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(ActivityStore.storageKey, 'invalid');
      final store = ActivityStore(preferences);
      await store.load();
      expect(store.loaded, isFalse);
      expect(store.error, isNotNull);
      expect(preferences.getString(ActivityStore.storageKey), 'invalid');
      store.dispose();
    },
  );
}
