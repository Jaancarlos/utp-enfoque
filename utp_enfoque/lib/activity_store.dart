import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'activity.dart';
import 'reminder_service.dart';

class ActivityStore extends ChangeNotifier {
  ActivityStore(this.preferences, {this.client, this.reminders})
    : _ownerId = client?.auth.currentUser?.id;

  static const storageKey = 'utp_enfoque.activities.v1';
  final SharedPreferences preferences;
  final SupabaseClient? client;
  final ReminderService? reminders;
  final String? _ownerId;
  List<Activity> _activities = [];
  bool busy = false;
  bool loaded = false;
  bool _disposed = false;
  int _loadGeneration = 0;
  String? error;
  bool connectionIssue = false;
  String? reminderWarning;
  String get reminderOwner => _ownerId ?? 'local';

  List<Activity> get activities => List.unmodifiable(_activities);
  bool get local => client == null;

  Future<void> load() async {
    if (busy || _disposed) return;
    final loadGeneration = ++_loadGeneration;
    busy = true;
    error = null;
    if (!_disposed) notifyListeners();
    try {
      final cloud = client;
      final List<dynamic> rows;
      if (cloud == null) {
        final saved = preferences.getString(storageKey);
        rows = saved == null ? [] : jsonDecode(saved) as List<dynamic>;
      } else {
        final ownerId = _requireOwner();
        rows = await cloud
            .from('activities')
            .select()
            .eq('user_id', ownerId)
            .order('due_at');
        _requireOwner();
      }
      if (_disposed || loadGeneration != _loadGeneration) return;
      _activities = rows
          .map(
            (row) => Activity.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
      _sort();
      loaded = true;
      await _syncReminders();
    } on AuthException {
      if (_disposed || loadGeneration != _loadGeneration) return;
      error =
          'Tu sesión cambió. Vuelve a iniciar sesión para ver tus actividades.';
    } catch (_) {
      if (_disposed || loadGeneration != _loadGeneration) return;
      error = 'No pudimos cargar tus actividades. Vuelve a intentarlo.';
    } finally {
      if (loadGeneration == _loadGeneration) {
        busy = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  void cancelLoad() {
    if (!busy || loaded || _disposed) return;
    _loadGeneration++;
    busy = false;
    error = 'Carga cancelada. Puedes volver a intentarlo.';
    notifyListeners();
  }

  Future<bool> save(Activity activity) async {
    if (busy || !loaded || _disposed) return false;
    busy = true;
    error = null;
    connectionIssue = false;
    if (!_disposed) notifyListeners();
    try {
      final next = _activities.where((a) => a.id != activity.id).toList()
        ..add(activity);
      final cloud = client;
      if (cloud == null) {
        final saved = await preferences.setString(
          storageKey,
          jsonEncode(next.map((a) => a.toJson()).toList()),
        );
        if (!saved) throw StateError('Local write failed');
      } else {
        await cloud.from('activities').upsert({
          ...activity.toJson(),
          'user_id': _requireOwner(),
        });
        _requireOwner();
      }
      _activities = next;
      _sort();
      await _syncReminders();
      return true;
    } on AuthException {
      error = 'Tu sesión cambió. Vuelve a iniciar sesión antes de guardar.';
      return false;
    } catch (failure) {
      connectionIssue =
          failure is http.ClientException || failure is TimeoutException;
      error = connectionIssue
          ? 'Revisa tu conexión y vuelve a intentarlo. Conservamos los datos del formulario.'
          : 'No se guardó el cambio. Conservamos los datos para que reintentes.';
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _sort() {
    _activities.sort((a, b) => a.dueAt.compareTo(b.dueAt));
  }

  Future<void> _syncReminders() async {
    if (_disposed) return;
    await reminders?.synchronize(reminderOwner, _activities);
    if (!_disposed) reminderWarning = reminders?.warning;
  }

  Future<bool> delete(Activity activity) async {
    if (busy || !loaded || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final next = _activities.where((a) => a.id != activity.id).toList();
      final cloud = client;
      if (cloud == null) {
        final saved = await preferences.setString(
          storageKey,
          jsonEncode(next.map((a) => a.toJson()).toList()),
        );
        if (!saved) throw StateError('Local write failed');
      } else {
        await cloud
            .from('activities')
            .delete()
            .eq('id', activity.id)
            .eq('user_id', _requireOwner());
        _requireOwner();
      }
      _activities = next;
      await _syncReminders();
      return true;
    } on AuthException {
      error = 'Tu sesión cambió. Vuelve a iniciar sesión antes de eliminar.';
      return false;
    } catch (_) {
      error = 'No pudimos eliminar la actividad. Inténtalo nuevamente.';
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  String _requireOwner() {
    final userId = client?.auth.currentUser?.id;
    if (userId == null || userId != _ownerId) {
      throw const AuthException('La sesión cambió.');
    }
    return userId;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
