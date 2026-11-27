import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account_lifecycle_service.dart';
import 'account_pages.dart';
import 'password_recovery_service.dart';
import 'reminder_service.dart';

class AccountGate extends StatefulWidget {
  const AccountGate({
    required this.client,
    required this.service,
    required this.builder,
    this.reminders,
    super.key,
  });
  final SupabaseClient client;
  final AccountLifecycleService service;
  final ReminderService? reminders;
  final Widget Function(ValueChanged<AccountState>, bool managementAvailable)
  builder;
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> with WidgetsBindingObserver {
  AccountState? _state;
  bool _loading = false, _restored = false, _backendUnavailable = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      if (_state == null) _error = null;
    });
    try {
      final next = await widget.service.load(widget.client);
      if (!mounted) return;
      await widget.reminders?.setOwner(
        next.active ? widget.client.auth.currentUser?.id : null,
      );
      if (!mounted) return;
      final changed =
          _backendUnavailable ||
          (_state != null && _state!.status != next.status);
      if (changed && !next.active) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      setState(() {
        _state = next;
        _backendUnavailable = false;
        _error = null;
      });
    } on AccountBackendUnavailable {
      // Never replace a known paused/pending account with legacy access.
      // Authentication and all database RLS checks continue to apply.
      if (mounted && _state == null) {
        setState(() {
          _backendUnavailable = true;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted && _state == null) {
        setState(
          () => _error =
              'No pudimos comprobar el estado de tu cuenta. Revisa tu conexión e inténtalo nuevamente.',
        );
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _changed(AccountState next) async {
    final previous = _state;
    await widget.reminders?.setOwner(
      next.active ? widget.client.auth.currentUser?.id : null,
    );
    if (!mounted) return;
    setState(() {
      _state = next;
      _restored = previous?.status == 'pending_deletion' && next.active;
      _error = null;
    });
  }

  Future<void> _logout() async {
    await widget.reminders?.setOwner(null);
    await clearRecoverySession(widget.client);
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null && _backendUnavailable) {
      return widget.builder(_changed, false);
    }
    if (state == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _error == null
                  ? const CircularProgressIndicator(
                      semanticsLabel: 'Comprobando cuenta',
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _refresh,
                          child: const Text('Reintentar'),
                        ),
                        TextButton(
                          onPressed: _logout,
                          child: const Text('Volver al acceso'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      );
    }
    if (state.active && !_restored) return widget.builder(_changed, true);
    return AccountStatusPage(
      state: state,
      client: widget.client,
      service: widget.service,
      onChanged: _changed,
      onLogout: _logout,
      onRefresh: _refresh,
      restored: _restored,
      onContinue: () => setState(() => _restored = false),
    );
  }
}
