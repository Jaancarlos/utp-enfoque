import 'dart:async';

import 'package:utp_enfoque/activity.dart';
import 'package:utp_enfoque/reminder_service.dart';

class FakeReminderBackend implements ReminderBackend {
  @override
  bool get supported => true;
  ReminderAccess permissions = const ReminderAccess(
    notifications: true,
    exact: true,
  );
  final scheduled =
      <int, ({Activity activity, DateTime at, String payload, bool exact})>{};
  final cancelled = <int>[];
  int cancelAllCount = 0;
  int permissionRequests = 0;
  bool failScheduling = false;
  Completer<void>? scheduleGate;
  Completer<void>? scheduleStarted;
  void Function(String?)? tap;

  @override
  Future<void> initialize(void Function(String?) onTap) async {
    tap = onTap;
  }

  @override
  Future<ReminderAccess> access({bool request = false}) async {
    if (request) permissionRequests++;
    return permissions;
  }

  @override
  Future<bool> schedule({
    required int id,
    required Activity activity,
    required DateTime at,
    required String payload,
    required bool exact,
  }) async {
    if (scheduleStarted?.isCompleted == false) scheduleStarted!.complete();
    await scheduleGate?.future;
    if (failScheduling) throw StateError('Native scheduler unavailable');
    scheduled[id] = (
      activity: activity,
      at: at,
      payload: payload,
      exact: exact,
    );
    return exact;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    scheduled.clear();
  }
}
