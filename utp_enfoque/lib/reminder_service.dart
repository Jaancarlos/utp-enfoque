import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'activity.dart';

class ReminderAccess {
  const ReminderAccess({required this.notifications, required this.exact});
  final bool notifications;
  final bool exact;
}

class ReminderTarget {
  const ReminderTarget(this.owner, this.activityId);
  final String owner;
  final String activityId;

  String encode() =>
      jsonEncode({'v': 1, 'owner': owner, 'activity': activityId});

  static ReminderTarget? decode(String? value) {
    try {
      final data = jsonDecode(value ?? '') as Map;
      if (data['v'] != 1 ||
          data['owner'] is! String ||
          data['activity'] is! String ||
          (data['owner'] as String).isEmpty ||
          (data['activity'] as String).isEmpty) {
        return null;
      }
      return ReminderTarget(
        data['owner'] as String,
        data['activity'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

abstract class ReminderBackend {
  bool get supported;
  Future<void> initialize(void Function(String?) onTap);
  Future<ReminderAccess> access({bool request = false});

  /// Returns whether the system accepted an exact alarm (false means inexact).
  Future<bool> schedule({
    required int id,
    required Activity activity,
    required DateTime at,
    required String payload,
    required bool exact,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

DateTime reminderTime(Activity activity) =>
    activity.dueAt.subtract(Duration(minutes: activity.reminderMinutes));

bool needsReminder(Activity activity, DateTime now) =>
    !activity.completed &&
    activity.reminderMinutes > 0 &&
    reminderTime(activity).isAfter(now);

/// Serializes native operations so a delayed save can never restore another
/// account's alarms after logout. Activity persistence remains independent.
class ReminderService extends ChangeNotifier {
  ReminderService(this.preferences, this.backend, {this.now = DateTime.now}) {
    _owner = preferences.getString(ownerKey);
    try {
      final raw = preferences.getString(idsKey);
      if (raw != null) {
        final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        for (final entry in data.entries) {
          if (entry.value is! int ||
              entry.value <= 0 ||
              entry.value >= 2147483647 ||
              _ids.containsValue(entry.value)) {
            throw const FormatException();
          }
          _ids[entry.key] = entry.value as int;
        }
      }
    } catch (_) {
      _ids.clear();
      _resetIds = true;
    }
  }

  static const idsKey = 'utp_enfoque.reminder_ids.v1';
  static const ownerKey = 'utp_enfoque.reminder_owner.v1';
  final SharedPreferences preferences;
  final ReminderBackend backend;
  final DateTime Function() now;
  final Map<String, int> _ids = {};
  String? _owner;
  bool _resetIds = false;
  bool _ready = false;
  bool _disposed = false;
  bool _ownerSelected = false;
  int _generation = 0;
  Future<void> _queue = Future.value();
  ReminderAccess access = const ReminderAccess(
    notifications: false,
    exact: false,
  );
  String? warning;
  ReminderTarget? pendingOpen;
  bool get supported => backend.supported;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<void> initialize() async {
    if (_ready || !supported) return;
    try {
      await backend.initialize((payload) {
        pendingOpen = ReminderTarget.decode(payload);
        _changed();
      });
      if (_resetIds) {
        await backend.cancelAll();
        await preferences.remove(idsKey);
        _resetIds = false;
      }
      access = await backend.access();
      _ready = true;
      warning = null;
    } catch (_) {
      warning = 'No pudimos iniciar los recordatorios. Reintenta desde Perfil.';
    }
    _changed();
  }

  Future<void> setOwner(String? owner) {
    if (_ownerSelected && _owner == owner) return _queue;
    final previous = _owner;
    _owner = owner;
    _ownerSelected = true;
    _generation++;
    return _serial(() async {
      if (!supported) return;
      await initialize();
      try {
        if (previous != owner || owner == null) await backend.cancelAll();
        if (owner == null) {
          await preferences.remove(ownerKey);
        } else {
          await preferences.setString(ownerKey, owner);
        }
      } catch (_) {
        warning =
            'No pudimos actualizar los recordatorios. Reintenta desde Perfil.';
      }
      _changed();
    });
  }

  Future<void> requestAccess() => _serial(() async {
    if (!supported) return;
    await initialize();
    try {
      access = await backend.access(request: true);
    } catch (_) {
      warning = 'No pudimos comprobar los permisos de notificaciones.';
    }
    _changed();
  });

  /// Removes identifiers of a permanently deleted account after cancelling its
  /// native notifications. Unrelated local-mode activities remain untouched.
  Future<void> forgetOwner(String owner) async {
    await setOwner(null);
    await _serial(() async {
      _ids.removeWhere((key, _) => key.startsWith('$owner|'));
      if (pendingOpen?.owner == owner) pendingOpen = null;
      await preferences.setString(idsKey, jsonEncode(_ids));
      _changed();
    });
  }

  Future<void> synchronize(String owner, List<Activity> activities) {
    final generation = _generation;
    final snapshot = List<Activity>.of(activities);
    bool current() =>
        !_disposed && _owner == owner && generation == _generation;
    return _serial(() async {
      if (!supported || !current()) return;
      await initialize();
      if (!_ready || !current()) return;
      try {
        access = await backend.access();
        final desired = snapshot.where((a) => needsReminder(a, now())).toList();
        final wantedKeys = desired.map((a) => '$owner|${a.id}').toSet();
        for (final entry in _ids.entries) {
          if (!current()) return;
          if (entry.key.startsWith('$owner|') &&
              (!wantedKeys.contains(entry.key) || !access.notifications)) {
            await backend.cancel(entry.value);
          }
        }
        if (!current()) return;
        if (desired.isEmpty) {
          warning = null;
          _changed();
          return;
        }
        if (!access.notifications) {
          warning =
              'Activa las notificaciones en Perfil para recibir tus recordatorios.';
          _changed();
          return;
        }
        var nextId = _ids.values.fold<int>(0, (a, b) => a > b ? a : b) + 1;
        for (final activity in desired) {
          _ids.putIfAbsent('$owner|${activity.id}', () => nextId++);
        }
        final saved = await preferences.setString(idsKey, jsonEncode(_ids));
        if (!saved) {
          throw StateError('No se pudo guardar la asignación de avisos.');
        }
        var exact = access.exact;
        for (final activity in desired) {
          if (!current()) return;
          final at = reminderTime(activity);
          if (!at.isAfter(now())) continue;
          final applied = await backend.schedule(
            id: _ids['$owner|${activity.id}']!,
            activity: activity,
            at: at,
            payload: ReminderTarget(owner, activity.id).encode(),
            exact: access.exact,
          );
          exact = exact && applied;
        }
        if (!current()) return;
        warning = exact
            ? null
            : 'Android puede retrasar el aviso. Activa los avisos puntuales en Perfil.';
      } catch (_) {
        if (current()) {
          warning =
              'No pudimos actualizar los recordatorios. Reintenta desde Perfil.';
        }
      }
      if (current()) _changed();
    });
  }

  ReminderTarget? takeOpen() {
    final value = pendingOpen;
    pendingOpen = null;
    return value;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
