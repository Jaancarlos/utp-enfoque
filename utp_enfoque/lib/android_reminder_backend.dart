import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'activity.dart';
import 'reminder_service.dart';

class AndroidReminderBackend implements ReminderBackend {
  AndroidReminderBackend({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();
  final FlutterLocalNotificationsPlugin _plugin;
  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize(void Function(String?) onTap) async {
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_enfoque'),
      ),
      onDidReceiveNotificationResponse: (response) => onTap(response.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      onTap(launch!.notificationResponse?.payload);
    }
  }

  @override
  Future<ReminderAccess> access({bool request = false}) async {
    var notifications = await _android?.areNotificationsEnabled() ?? false;
    if (request && !notifications) {
      notifications = await _android?.requestNotificationsPermission() ?? false;
    }
    var exact = await _android?.canScheduleExactNotifications() ?? false;
    if (request && notifications && !exact) {
      exact = await _android?.requestExactAlarmsPermission() ?? false;
    }
    return ReminderAccess(notifications: notifications, exact: exact);
  }

  @override
  Future<bool> schedule({
    required int id,
    required Activity activity,
    required DateTime at,
    required String payload,
    required bool exact,
  }) async {
    final body =
        '${activity.course}\nEntrega: ${DateFormat('dd/MM/yyyy · HH:mm', 'es_PE').format(activity.dueAt.toLocal())}';
    Future<void> send(bool precise) => _plugin.zonedSchedule(
      id: id,
      title: activity.title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'academic_reminders_v1',
          'Recordatorios de actividades',
          channelDescription:
              'Avisos antes del vencimiento de tus entregas académicas',
          importance: Importance.high,
          priority: Priority.high,
          color: const Color(0xFFC8102E),
          visibility: NotificationVisibility.private,
          category: AndroidNotificationCategory.reminder,
          styleInformation: BigTextStyleInformation(body),
        ),
      ),
      androidScheduleMode: precise
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
    try {
      await send(exact);
      return exact;
    } on PlatformException catch (error) {
      if (!exact || error.code != 'exact_alarms_not_permitted') rethrow;
      await send(false);
      return false;
    }
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
  @override
  Future<void> cancelAll() => _plugin.cancelAll();
}
