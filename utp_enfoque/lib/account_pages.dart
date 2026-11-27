import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account_lifecycle_service.dart';
import 'app_theme.dart';
import 'design_widgets.dart';

String limaDate(DateTime value, {bool time = false}) => DateFormat(
  time ? "d 'de' MMMM 'de' yyyy 'a las' HH:mm" : "d 'de' MMMM 'de' yyyy",
  'es_PE',
).format(value.toUtc().subtract(const Duration(hours: 5)));

class AccountPage extends StatefulWidget {
  const AccountPage({
    required this.client,
    required this.service,
    required this.name,
    this.managementAvailable = true,
    super.key,
  });
  final SupabaseClient client;
  final AccountLifecycleService service;
  final String name;
  final bool managementAvailable;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  String _view = 'account';
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  void _show(String view) => setState(() {
    _view = view;
    _error = null;
  });
  Widget _step(int step, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      children: [
        Row(
          children: [
            Text(
              'PASO $step DE 3',
              style: const TextStyle(
                color: brand,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(color: secondary, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(
            3,
            (i) => Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == 2 ? 0 : 6),
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < step ? brand : border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
  Future<void> _submit(String action) async {
    final password = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PasswordConfirmation(
        label: action == 'deactivate'
            ? 'Desactivar temporalmente'
            : 'Programar eliminación',
      ),
    );
    if (password == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.service.passwordAction(
        widget.client,
        action,
        password,
      );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is AccountStateException
              ? e.message
              : 'No pudimos completar la solicitud. Revisa tu conexión e inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _heroIcon(String asset) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      width: _view == 'warning' ? 48 : 56,
      height: _view == 'warning' ? 48 : 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DesignIcon(asset, size: 24),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final warning = _view == 'warning',
        confirm = _view == 'confirm',
        deactivate = _view == 'deactivate';
    final title = warning
        ? 'Eliminar cuenta'
        : confirm
        ? 'Confirmar eliminación'
        : deactivate
        ? 'Desactivar cuenta'
        : 'Cuenta institucional';
    final children = <Widget>[];
    final actions = <Widget>[];
    if (_view == 'account') {
      children.addAll([
        titleBlock(
          context,
          'Tu cuenta de UTP Enfoque',
          'Administra tu acceso y los datos de tu perfil.',
        ),
        const SizedBox(height: 16),
        InfoTile(
          asset: 'fig_ef1f0',
          title: widget.name.isEmpty ? 'Estudiante UTP' : widget.name,
          body: widget.client.auth.currentUser?.email ?? '',
        ),
        sectionLabel('GESTIÓN DE LA CUENTA'),
        const SizedBox(height: 4),
        SurfaceCard(
          padding: 0,
          child: ProfileOption(
            asset: 'fig_5a13d',
            title: 'Desactivar temporalmente',
            subtitle: 'Pausa tu acceso y conserva tus datos.',
            onTap: widget.managementAvailable
                ? () => _show('deactivate')
                : null,
          ),
        ),
        const SizedBox(height: 12),
        SurfaceCard(
          padding: 0,
          color: dangerTint,
          borderColor: brand,
          child: ProfileOption(
            asset: 'fig_d82f2',
            title: 'Eliminar cuenta de UTP Enfoque',
            subtitle: 'Revisa qué datos se eliminan y cuándo.',
            danger: true,
            onTap: widget.managementAvailable ? () => _show('warning') : null,
          ),
        ),
      ]);
      if (!widget.managementAvailable) {
        children.addAll([
          const SizedBox(height: 16),
          const InfoTile(
            asset: 'fig_af10d',
            title: 'Gestión de cuenta en preparación',
            body:
                'La desactivación y eliminación todavía no están disponibles. Puedes seguir usando tus actividades y preferencias.',
          ),
        ]);
        actions.add(
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Volver al perfil'),
          ),
        );
      }
    } else if (warning) {
      children.addAll([
        _step(1, 'Antes de continuar'),
        _heroIcon('fig_d59e6'),
        const SizedBox(height: 16),
        titleBlock(
          context,
          'Eliminar cuenta de UTP Enfoque',
          'Revisa qué ocurre con tus datos y cómo puedes revertir la solicitud.',
        ),
        const SizedBox(height: 12),
        const InfoTile(
          asset: 'fig_1ef22',
          title: 'Datos que se eliminarán',
          body:
              'Tu perfil, actividades, recordatorios y preferencias de UTP Enfoque.',
          color: dangerTint,
          accent: brand,
        ),
        const SizedBox(height: 12),
        const InfoTile(
          asset: 'fig_af10d',
          title: '30 días para cancelar',
          body:
              'Durante ese plazo conservamos tus datos. Al terminar, se eliminarán.',
        ),
        const SizedBox(height: 12),
        const InfoTile(
          asset: 'fig_9013e',
          title: 'Correo institucional',
          body:
              'Tu correo institucional se administra por separado, en los servicios de UTP.',
        ),
      ]);
      actions.addAll([
        FilledButton(
          onPressed: () => _show('confirm'),
          child: const Text('Continuar con la eliminación'),
        ),
        OutlinedButton(
          onPressed: () => _show('deactivate'),
          child: const Text('Prefiero desactivar mi cuenta'),
        ),
      ]);
    } else if (confirm) {
      final valid = _confirmation.text == 'ELIMINAR';
      children.addAll([
        _step(2, 'Confirmación'),
        titleBlock(
          context,
          'Confirma tu solicitud',
          'Escribe ELIMINAR para programar la eliminación de tu cuenta de UTP Enfoque.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Escribe ELIMINAR para confirmar',
          style: TextStyle(color: secondary, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('deleteConfirmationWord'),
          controller: _confirmation,
          enabled: !_busy,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
            LengthLimitingTextInputFormatter(8),
            TextInputFormatter.withFunction(
              (old, next) => next.copyWith(text: next.text.toUpperCase()),
            ),
          ],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Escribe aquí',
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: valid ? success : brand),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: valid ? success : brand, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              if (valid) ...[
                const DesignIcon('fig_3aed4', size: 16),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  valid
                      ? 'Confirmación correcta'
                      : '${_confirmation.text.length} de 8 letras ingresadas',
                  style: TextStyle(
                    color: valid ? success : secondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const InfoTile(
          asset: 'fig_af10d',
          title: 'Puedes cancelar la solicitud',
          body: 'El plazo de gracia comienza al programar la eliminación.',
        ),
      ]);
      actions.addAll([
        FilledButton(
          onPressed: _busy || !valid ? null : () => _submit('request_deletion'),
          child: Text(_busy ? 'Programando…' : 'Programar eliminación'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => _show('warning'),
          child: const Text('Cancelar'),
        ),
      ]);
    } else {
      children.addAll([
        _heroIcon('fig_94b91'),
        const SizedBox(height: 16),
        titleBlock(
          context,
          'Pausa tu cuenta',
          'Si necesitas un descanso, puedes desactivar temporalmente tu acceso a UTP Enfoque.',
        ),
        const SizedBox(height: 16),
        const InfoTile(
          asset: 'fig_490ec',
          title: 'Tus datos se conservan',
          body:
              'Tu perfil, actividades, recordatorios y preferencias estarán disponibles cuando reactives la cuenta.',
        ),
        const SizedBox(height: 16),
        const InfoTile(
          asset: 'fig_af10d',
          title: 'Vuelve cuando quieras',
          body: 'Podrás reactivar la cuenta y retomar tus actividades.',
        ),
      ]);
      actions.addAll([
        FilledButton(
          onPressed: _busy ? null : () => _submit('deactivate'),
          child: Text(_busy ? 'Desactivando…' : 'Desactivar temporalmente'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => _show('warning'),
          child: const Text('Volver a la advertencia'),
        ),
      ]);
    }
    if (_error != null) {
      children.addAll([
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ]);
    }
    return DesignPage(
      title: title,
      canPop: !_busy,
      onBack: _busy
          ? null
          : () => _view == 'account'
                ? Navigator.pop(context)
                : _show(_view == 'confirm' ? 'warning' : 'account'),
      actions: actions,
      children: children,
    );
  }
}

class _PasswordConfirmation extends StatefulWidget {
  const _PasswordConfirmation({required this.label});
  final String label;
  @override
  State<_PasswordConfirmation> createState() => _PasswordConfirmationState();
}

class _PasswordConfirmationState extends State<_PasswordConfirmation> {
  final _password = TextEditingController();
  bool _hidden = true;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      24,
      24,
      MediaQuery.viewInsetsOf(context).bottom + 24,
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Verifica tu identidad',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const Text(
            'Confirma con tu contraseña actual. Tu cuenta se mantendrá durante el plazo indicado.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('deleteAccountPassword'),
            controller: _password,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Contraseña actual',
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _password.text.isEmpty
                ? null
                : () {
                    final value = _password.text;
                    _password.clear();
                    Navigator.pop(context, value);
                  },
            child: Text(widget.label),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Conservar mi cuenta'),
          ),
        ],
      ),
    ),
  );
}

class AccountStatusPage extends StatefulWidget {
  const AccountStatusPage({
    required this.state,
    required this.client,
    required this.service,
    required this.onChanged,
    required this.onLogout,
    this.restored = false,
    this.onContinue,
    this.onRefresh,
    super.key,
  });
  final AccountState state;
  final SupabaseClient client;
  final AccountLifecycleService service;
  final ValueChanged<AccountState> onChanged;
  final VoidCallback onLogout;
  final bool restored;
  final VoidCallback? onContinue;
  final VoidCallback? onRefresh;
  @override
  State<AccountStatusPage> createState() => _AccountStatusPageState();
}

class _AccountStatusPageState extends State<AccountStatusPage> {
  String _view = 'status';
  bool _busy = false;
  String? _error;
  Future<void> _change(String action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final state = await widget.service.change(widget.client, action);
      if (mounted) widget.onChanged(state);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is AccountStateException
              ? e.message
              : 'No pudimos guardar el cambio. Revisa tu conexión e inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _receipt {
    final s = widget.state;
    return 'Solicitud de eliminación de UTP Enfoque\nReferencia: ${s.requestId}\nPara ${widget.client.auth.currentUser?.email ?? ''}\n\nRegistramos tu solicitud el ${limaDate(s.requestedAt!)}. La eliminación está prevista para el ${limaDate(s.deleteAfter!, time: true)} (hora de Lima).\n\nEl perfil, las actividades y los recordatorios se conservan durante el periodo de gracia. Si la solicitud sigue activa al terminar el plazo, esos datos se eliminarán.\n\nPara conservar tu cuenta, selecciona Cancelar solicitud y confirma antes del ${limaDate(s.deleteAfter!, time: true)} (hora de Lima).\n\nSi tú no hiciste esta solicitud, cancélala cuanto antes.';
  }

  @override
  void didUpdateWidget(covariant AccountStatusPage old) {
    super.didUpdateWidget(old);
    if (old.state.status != widget.state.status ||
        old.restored != widget.restored) {
      _view = 'status';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    if (widget.restored || s.status == 'deactivated' || s.status == 'deleted') {
      final restored = widget.restored, deleted = s.status == 'deleted';
      return Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (bounds.maxHeight - 48).clamp(0, double.infinity),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: restored || deleted ? successTint : tint,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: DesignIcon(
                            restored || deleted ? 'fig_28320' : 'fig_cb5bd',
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        restored
                            ? 'Solicitud cancelada'
                            : deleted
                            ? 'Cuenta eliminada'
                            : 'Cuenta desactivada',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        restored
                            ? 'Tu cuenta de UTP Enfoque vuelve a estar activa. Puedes volver a tus actividades.'
                            : deleted
                            ? 'Finalizó el periodo de gracia y se eliminaron los datos de tu cuenta de UTP Enfoque.'
                            : 'Tu acceso está en pausa. Puedes reactivar tu cuenta para volver a tus actividades.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: secondary),
                      ),
                      if (deleted) ...[
                        const SizedBox(height: 24),
                        const InfoTile(
                          asset: 'fig_4729a',
                          title: 'Alcance de la eliminación',
                          body:
                              'Perfil, actividades y recordatorios de UTP Enfoque.',
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const Spacer(flex: 2),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : restored
                            ? widget.onContinue
                            : deleted
                            ? widget.onLogout
                            : () => _change('reactivate'),
                        child: Text(
                          _busy
                              ? 'Guardando…'
                              : restored
                              ? 'Volver a mi cuenta'
                              : deleted
                              ? 'Ir al acceso'
                              : 'Reactivar cuenta',
                        ),
                      ),
                      if (!restored && !deleted)
                        TextButton(
                          onPressed: _busy ? null : widget.onLogout,
                          child: const Text('Cerrar sesión'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final cancel = _view == 'cancel',
        receipt = _view == 'receipt',
        plain = _view == 'plain';
    final email = widget.client.auth.currentUser?.email ?? '';
    final children = <Widget>[], actions = <Widget>[];
    if (cancel) {
      children.addAll([
        Center(
          child: Container(
            width: 68,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const DesignIcon('fig_ec291', size: 24),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '¿Cancelar la eliminación?',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Si cancelas la solicitud, tu cuenta volverá a estar activa con tus actividades y preferencias.',
          textAlign: TextAlign.center,
          style: TextStyle(color: secondary),
        ),
        const SizedBox(height: 24),
        const InfoTile(
          asset: 'fig_3b2db',
          title: 'Tu cuenta volverá a estar disponible',
          body:
              'Podrás entrar a UTP Enfoque y continuar desde donde lo dejaste.',
          color: successTint,
          accent: success,
        ),
      ]);
      actions.addAll([
        FilledButton(
          onPressed: _busy ? null : () => _change('cancel_deletion'),
          child: Text(_busy ? 'Cancelando…' : 'Sí, cancelar solicitud'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => setState(() => _view = 'status'),
          child: const Text('Mantener solicitud'),
        ),
      ]);
    } else if (receipt || plain) {
      if (!plain) {
        children.addAll([
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'UTP Enfoque',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  'Para $email',
                  style: const TextStyle(fontSize: 12, color: secondary),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Puedes revertir tu solicitud durante 30 días.',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ]);
      }
      children.add(
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!plain) ...[const BrandLogo(), const SizedBox(height: 12)],
              SelectableText(_receipt, style: const TextStyle(height: 1.6)),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: _receipt));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Comprobante copiado')),
                    );
                  }
                },
                child: const Text('Copiar comprobante'),
              ),
            ],
          ),
        ),
      );
      actions.addAll([
        FilledButton(
          onPressed: s.canCancel
              ? () => setState(() => _view = 'cancel')
              : null,
          child: const Text('Cancelar solicitud'),
        ),
        OutlinedButton(
          onPressed: () => setState(() => _view = plain ? 'receipt' : 'plain'),
          child: Text(plain ? 'Volver al comprobante' : 'Ver versión en texto'),
        ),
      ]);
    } else {
      children.addAll([
        Row(
          children: [
            const Text(
              'PASO 3 DE 3',
              style: TextStyle(
                color: brand,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            const Text(
              'Solicitud programada',
              style: TextStyle(color: secondary, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(height: 4, color: brand),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const DesignIcon('fig_47c1a', size: 24),
          ),
        ),
        const SizedBox(height: 12),
        titleBlock(
          context,
          'Eliminación programada',
          'Tu solicitud está registrada. Puedes cancelarla durante el periodo de gracia.',
        ),
        const SizedBox(height: 16),
        InfoTile(
          asset: 'fig_8a1af',
          title: 'Fecha de eliminación',
          titleColor: brand,
          body: '${limaDate(s.deleteAfter!, time: true)} (hora de Lima).',
          color: tint,
        ),
        const SizedBox(height: 16),
        InfoTile(
          asset: 'fig_af10d',
          title: 'Hasta cuándo puedes cancelar',
          body:
              'Antes del ${limaDate(s.deleteAfter!, time: true)} (hora de Lima).',
        ),
        const SizedBox(height: 16),
        InfoTile(
          asset: 'fig_9013e',
          title: 'Comprobante de la solicitud',
          body:
              'Disponible en esta pantalla para $email. Puedes consultar y copiar la versión en texto.',
        ),
      ]);
      actions.addAll([
        FilledButton(
          onPressed: s.canCancel
              ? () => setState(() => _view = 'cancel')
              : null,
          child: const Text('Cancelar solicitud'),
        ),
        OutlinedButton(
          onPressed: () => setState(() => _view = 'receipt'),
          child: const Text('Ver comprobante'),
        ),
        TextButton(
          onPressed: widget.onLogout,
          child: const Text('Cerrar sesión'),
        ),
      ]);
    }
    if (_error != null) {
      children.addAll([
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ]);
    }
    if (!s.canCancel) {
      children.addAll([
        const SizedBox(height: 16),
        const InfoTile(
          asset: 'fig_af10d',
          title: 'Plazo de cancelación finalizado',
          body:
              'La eliminación está en proceso. Actualiza el estado para comprobar si ha finalizado.',
        ),
      ]);
    }
    if (widget.onRefresh != null && (_error != null || !s.canCancel)) {
      actions.add(
        TextButton(
          onPressed: _busy ? null : widget.onRefresh,
          child: const Text('Actualizar estado'),
        ),
      );
    }
    return DesignPage(
      title: cancel
          ? 'Cancelar solicitud'
          : plain
          ? 'Versión en texto'
          : receipt
          ? 'Comprobante'
          : 'Solicitud de eliminación',
      canPop: !_busy,
      onBack: cancel || plain || receipt
          ? () => setState(() => _view = plain ? 'receipt' : 'status')
          : null,
      actions: actions,
      children: children,
    );
  }
}
