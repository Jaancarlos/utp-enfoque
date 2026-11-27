import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'activity.dart';
import 'account_lifecycle_service.dart';
import 'coachmark.dart';
import 'design_widgets.dart';
import 'profile_page.dart';
import 'activity_form.dart';
import 'activity_store.dart';
import 'app_theme.dart';
import 'reminder_service.dart';
import 'student_profile.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    required this.preferences,
    required this.settings,
    this.cloud,
    this.user,
    this.reminders,
    this.lifecycleService,
    this.onAccountChanged,
    this.enableCoachmarks = true,
    this.accountManagementAvailable = true,
    super.key,
  });
  final SharedPreferences preferences;
  final AppSettings settings;
  final SupabaseClient? cloud;
  final User? user;
  final ReminderService? reminders;
  final AccountLifecycleService? lifecycleService;
  final ValueChanged<AccountState>? onAccountChanged;
  final bool enableCoachmarks;
  final bool accountManagementAvailable;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final ActivityStore store;
  int _tab = 0;
  String _filter = 'Todas';
  Future<StudentProfile?>? _profileFuture;
  bool _openingReminder = false;
  final _addTarget = GlobalKey();
  bool _addGuidePending = false;
  Activity? _recentCompletion;
  int _completionGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store = ActivityStore(
      widget.preferences,
      client: widget.cloud,
      reminders: widget.reminders,
    );
    store.addListener(_openReminder);
    widget.reminders?.addListener(_openReminder);
    if (widget.cloud != null) _profileFuture = _fetchProfile();
    store.load();
    store.addListener(_offerAddGuide);
    _openReminder();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_openReminder);
    store.removeListener(_offerAddGuide);
    widget.reminders?.removeListener(_openReminder);
    store.dispose();
    super.dispose();
  }

  Future<StudentProfile?> _fetchProfile() async {
    try {
      final result = await StudentProfile.load(widget.cloud!);
      return result;
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && store.loaded && !store.busy) {
      widget.reminders?.synchronize(store.reminderOwner, store.activities);
    }
  }

  void _openReminder() {
    final reminders = widget.reminders;
    if (_openingReminder ||
        reminders?.pendingOpen == null ||
        !store.loaded ||
        store.busy) {
      return;
    }
    _openingReminder = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openingReminder = false;
      if (!mounted || !store.loaded || store.busy) return;
      final target = reminders!.takeOpen();
      if (target == null) return;
      if (target.owner != store.reminderOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Este recordatorio corresponde a otra cuenta.'),
          ),
        );
        return;
      }
      final matches = store.activities.where((a) => a.id == target.activityId);
      if (matches.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'La actividad del recordatorio ya no está disponible.',
            ),
          ),
        );
      } else {
        _detail(matches.first);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _delete(Activity activity, BuildContext detailContext) async {
    final confirmed = await showDialog<bool>(
      context: detailContext,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar actividad?'),
        content: const Text(
          'Se eliminará la actividad y se cancelará su recordatorio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final saved = await store.delete(activity);
    if (!mounted) return;
    if (saved && detailContext.mounted) Navigator.pop(detailContext);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved ? _savedMessage('Actividad eliminada') : store.error!,
        ),
      ),
    );
  }

  Future<void> _add() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityForm(
          store: store,
          enableCoachmarks: widget.enableCoachmarks,
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            store.reminderWarning == null
                ? 'Actividad guardada'
                : 'Actividad guardada. ${store.reminderWarning}',
          ),
        ),
      );
    }
  }

  String _savedMessage(String success) => store.reminderWarning == null
      ? success
      : '$success. ${store.reminderWarning}';

  Future<void> _toggle(Activity activity) async {
    final saved = await store.save(activity.withCompleted(!activity.completed));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (!saved) {
      messenger.showSnackBar(SnackBar(content: Text(store.error!)));
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    final generation = ++_completionGeneration;
    setState(() {
      _tab = 0;
      _recentCompletion = activity.completed
          ? null
          : activity.withCompleted(true);
    });
    final tone = widget.settings.highContrast ? ink : success;
    Future<void> undo() async {
      messenger.hideCurrentSnackBar();
      final restored = await store.save(activity);
      if (!mounted) return;
      setState(() => _recentCompletion = null);
      if (!restored) {
        messenger.showSnackBar(SnackBar(content: Text(store.error!)));
      }
    }

    final undoButton = TextButton(
      onPressed: undo,
      style: TextButton.styleFrom(
        foregroundColor: tone,
        textStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Deshacer'),
    );
    final closeButton = IconButton(
      tooltip: 'Cerrar confirmación',
      onPressed: messenger.hideCurrentSnackBar,
      icon: DesignIcon('fig_0ca72', size: 16, color: tone),
    );
    final label = Text(
      _savedMessage(
        activity.completed ? 'Actividad pendiente' : 'Actividad completada',
      ),
      style: TextStyle(color: tone, fontSize: 14, fontWeight: FontWeight.w600),
    );
    final notice = messenger.showSnackBar(
      SnackBar(
        elevation: 0,
        duration: const Duration(seconds: 4),
        persist: MediaQuery.accessibleNavigationOf(context),
        backgroundColor: widget.settings.highContrast
            ? Colors.white
            : successTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: tone),
        ),
        margin: const EdgeInsets.fromLTRB(24, 0, 24, 10),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        content: MediaQuery.textScalerOf(context).scale(1) > 1.4
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      DesignIcon('fig_a5ad9', size: 16, color: tone),
                      const SizedBox(width: 8),
                      Expanded(child: label),
                      closeButton,
                    ],
                  ),
                  Align(alignment: Alignment.centerRight, child: undoButton),
                ],
              )
            : Row(
                children: [
                  DesignIcon('fig_a5ad9', size: 16, color: tone),
                  const SizedBox(width: 8),
                  Expanded(child: label),
                  undoButton,
                  closeButton,
                ],
              ),
      ),
    );
    notice.closed.then((_) {
      if (mounted && generation == _completionGeneration) {
        setState(() => _recentCompletion = null);
      }
    });
  }

  void _detail(Activity activity) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final matches = store.activities.where((a) => a.id == activity.id);
            if (matches.isEmpty) {
              return Scaffold(
                appBar: AppBar(title: const Text('Detalle de actividad')),
                body: const Center(
                  child: Text('La actividad ya no está disponible.'),
                ),
              );
            }
            final current = matches.first;
            return Scaffold(
              appBar: AppBar(title: const Text('Detalle de actividad')),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${current.priority.toUpperCase()} · ${current.completed ? 'COMPLETADA' : 'PENDIENTE'}',
                            style: TextStyle(
                              color: current.completed
                                  ? const Color(0xFF047857)
                                  : brand,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            current.title,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(current.course),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Detalles de la entrega',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Entrega · ${DateFormat('EEEE d MMM · HH:mm', 'es_PE').format(current.dueAt)}',
                          ),
                          const SizedBox(height: 12),
                          Text('Tipo · ${current.type}'),
                          const SizedBox(height: 12),
                          Text(
                            'Recordatorio · ${reminderOptions[current.reminderMinutes] ?? 'Sin recordatorio'}',
                          ),
                        ],
                      ),
                    ),
                    if (current.description.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Descripción',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(current.description),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),
                    CoachmarkAnchor(
                      preferences: widget.preferences,
                      owner: store.reminderOwner,
                      name: 'completar',
                      eyebrow: 'SIGUE TU PROGRESO',
                      title: 'Marca tu actividad como completada',
                      body: 'Al completarla, saldrá de tu lista de pendientes.',
                      arrow: 'fig_00956',
                      enabled: widget.enableCoachmarks && !current.completed,
                      onTarget: () => _toggle(current),
                      child: FilledButton.icon(
                        onPressed: store.busy ? null : () => _toggle(current),
                        icon: Icon(
                          current.completed ? Icons.undo : Icons.check,
                        ),
                        label: Text(
                          current.completed
                              ? 'Volver a pendientes'
                              : 'Marcar como completada',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: store.busy
                          ? null
                          : () async {
                              final saved = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ActivityForm(
                                    store: store,
                                    activity: current,
                                    enableCoachmarks: widget.enableCoachmarks,
                                  ),
                                ),
                              );
                              if (saved == true && mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      _savedMessage('Actividad actualizada'),
                                    ),
                                  ),
                                );
                              }
                            },
                      child: const Text('Editar actividad'),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: store.busy
                          ? null
                          : () => _delete(current, context),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Eliminar actividad'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _activity(Activity a) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: a.completed ? const Color(0xFFECFDF5) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: a.completed
              ? const Color(0xFF047857)
              : Theme.of(context).colorScheme.outline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _detail(a),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: a.completed ? Colors.white : background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: a.completed
                      ? const DesignIcon('fig_a5ad9', size: 16)
                      : DesignIcon(
                          a.type == 'Lectura'
                              ? 'home_iconobook'
                              : 'home_iconoclipboard',
                          size: 18,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${a.completed ? 'COMPLETADA' : a.priority.toUpperCase()} · ${DateFormat('EEE d MMM HH:mm', 'es_PE').format(a.dueAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: a.completed
                            ? const Color(0xFF047857)
                            : secondary,
                      ),
                    ),
                    Text(
                      a.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration: a.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    Text(
                      a.course,
                      style: const TextStyle(fontSize: 12, color: secondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _home() {
    final pending = store.activities.where((a) => !a.completed).toList();
    final today = DateTime.now();
    final start = DateTime(
      today.year,
      today.month,
      today.day - today.weekday + 1,
    );
    final end = DateTime(start.year, start.month, start.day + 7);
    final week = pending
        .where((a) => !a.dueAt.isBefore(start) && a.dueAt.isBefore(end))
        .length;
    final items = pending
        .where(
          (a) =>
              _filter == 'Todas' ||
              (_filter == 'Alta prioridad' && a.priority == 'Alta') ||
              (_filter == 'Evaluaciones' && a.type == 'Evaluación'),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
      children: [
        const Text(
          'PORTAL ESTUDIANTE',
          style: TextStyle(
            color: brand,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        FutureBuilder<StudentProfile?>(
          future: _profileFuture,
          builder: (context, snapshot) {
            final metadataName = widget.user?.userMetadata?['first_name'];
            final names =
                snapshot.data?.firstName ??
                (metadataName is String ? metadataName : '');
            final first = names.trim().split(RegExp(r'\s+')).first;
            return Text(
              first.isEmpty ? '¡Hola!' : 'Hola, $first',
              style: Theme.of(context).textTheme.headlineMedium,
            );
          },
        ),
        if (store.local)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Modo local · Actividades guardadas en este dispositivo',
              style: TextStyle(fontSize: 12, color: secondary),
            ),
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PERIODO ACADÉMICO ${today.year}-${today.month < 7 ? 1 : 2}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pending.isEmpty
                    ? 'Tu semana empieza aquí'
                    : '$week ${week == 1 ? 'entrega' : 'entregas'} esta semana',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                pending.isEmpty
                    ? 'Organiza tus entregas en un solo lugar.'
                    : 'Organiza tus actividades académicas',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => setState(() {
                  _tab = 1;
                }),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.zero,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text('Ver próximas entregas')),
                    SizedBox(width: 8),
                    DesignIcon('home_iconoexternal', size: 15),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 4,
          children: [
            const Text(
              'Próximas actividades',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              '${pending.length} pendientes',
              style: const TextStyle(fontSize: 12, color: secondary),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: ['Todas', 'Alta prioridad', 'Evaluaciones']
              .map(
                (label) => ChoiceChip(
                  label: Text(label),
                  selected: _filter == label,
                  showCheckmark: false,
                  selectedColor: tint,
                  backgroundColor: Colors.white,
                  onSelected: (_) => setState(() {
                    _filter = label;
                  }),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty && _recentCompletion == null)
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 8),
                const DesignIcon('fig_454d3', size: 64),
                const SizedBox(height: 16),
                Text(
                  pending.isEmpty
                      ? 'Aún no tienes actividades'
                      : 'Sin actividades en este filtro',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  pending.isEmpty
                      ? 'Agrega tu primera tarea, lectura o evaluación para organizar tu semana.'
                      : 'Prueba otro filtro para ver tus actividades.',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _add,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(210, 52),
                  ),
                  child: const Text('Crear actividad'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        if (_recentCompletion != null) _activity(_recentCompletion!),
        ...items.map(_activity),
      ],
    );
  }

  Widget _agenda() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        'Próximas entregas',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 8),
      const Text('Tus actividades pendientes, ordenadas por fecha.'),
      const SizedBox(height: 24),
      if (store.activities.every((a) => a.completed))
        const Text('No tienes entregas pendientes.'),
      ...store.activities.where((a) => !a.completed).map(_activity),
    ],
  );

  Widget _progress() {
    final completed = store.activities.where((a) => a.completed).toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Tu progreso', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 24),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${completed.length} de ${store.activities.length} actividades completadas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: store.activities.isEmpty
                    ? 0
                    : completed.length / store.activities.length,
                semanticsLabel: 'Proporción de actividades completadas',
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ...completed.map(_activity),
      ],
    );
  }

  Widget _profile() => ProfilePage(
    profile: _profileFuture,
    settings: widget.settings,
    preferences: widget.preferences,
    client: widget.cloud,
    user: widget.user,
    reminders: widget.reminders,
    lifecycleService: widget.lifecycleService,
    onAccountChanged: widget.onAccountChanged,
    accountManagementAvailable: widget.accountManagementAvailable,
    onRefresh: () {
      setState(() {
        _profileFuture = _fetchProfile();
      });
    },
    onReplayGuides: () {
      setState(() => _tab = 0);
      _offerAddGuide();
    },
  );

  void _offerAddGuide() {
    if (!widget.enableCoachmarks ||
        !store.loaded ||
        store.busy ||
        _tab != 0 ||
        _addGuidePending ||
        !mounted) {
      return;
    }
    _addGuidePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        await Coachmark.show(
          context: context,
          target: _addTarget,
          preferences: widget.preferences,
          owner: store.reminderOwner,
          name: 'agregar',
          eyebrow: 'PRIMEROS PASOS',
          title: 'Agrega tu primera actividad',
          body:
              'Toca el botón + para registrar una tarea, una evaluación o una lectura.',
          arrow: 'fig_cdda1',
          onTarget: _add,
        );
      }
      _addGuidePending = false;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _loadingState() {
    Widget bar(double width) => Container(
      width: width,
      height: 12,
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(6),
      ),
    );
    final metadata =
        widget.user?.userMetadata?['first_name']?.toString().trim() ?? '';
    final name = metadata.isEmpty ? '' : metadata.split(RegExp(r'\s+')).first;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'PORTAL ESTUDIANTE',
          style: TextStyle(
            color: brand,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          name.isEmpty ? '¡Hola!' : 'Hola, $name',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              bar(160),
              const SizedBox(height: 10),
              bar(220),
              const SizedBox(height: 10),
              bar(180),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(
              child: Text(
                'Próximas actividades',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              'Actualizando…',
              style: TextStyle(fontSize: 12, color: secondary),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: ['Todas', 'Alta prioridad', 'Evaluaciones']
              .map(
                (label) => ChoiceChip(
                  label: Text(label),
                  selected: false,
                  onSelected: null,
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
        if (store.error == null) ...[
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                DesignIcon('fig_499be', size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cargando actividades…',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SurfaceCard(
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          bar(90),
                          const SizedBox(height: 6),
                          bar(180),
                          const SizedBox(height: 6),
                          bar(140),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: store.cancelLoad,
            child: const Text('Cancelar carga'),
          ),
        ] else ...[
          Semantics(
            liveRegion: true,
            child: SurfaceCard(child: Text(store.error!)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: store.busy ? null : store.load,
            child: const Text('Reintentar'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: _tab == 3
            ? const Row(
                children: [
                  SizedBox(width: 122, child: FittedBox(child: BrandLogo())),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mi perfil',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              )
            : const BrandLogo(),
        titleSpacing: 24,
        toolbarHeight:
            _tab == 3 && MediaQuery.textScalerOf(context).scale(1) > 1.5
            ? 144
            : _tab == 3
            ? 60
            : 76,
        actions: _tab == 3
            ? []
            : [
                IconButton(
                  tooltip: 'Ver próximas entregas',
                  onPressed: () => setState(() {
                    _tab = 1;
                  }),
                  icon: const DesignIcon('home_iconobell'),
                ),
                IconButton(
                  tooltip: 'Mi perfil',
                  onPressed: () => setState(() {
                    _tab = 3;
                  }),
                  icon: const DesignIcon('home_iconouser'),
                ),
                const SizedBox(width: 12),
              ],
      ),
      body: SafeArea(
        child: !store.loaded
            ? _loadingState()
            : switch (_tab) {
                0 => _home(),
                1 => _agenda(),
                2 => _progress(),
                _ => _profile(),
              },
      ),
      floatingActionButton:
          _tab < 2 && store.loaded && _recentCompletion == null
          ? FloatingActionButton(
              key: _addTarget,
              tooltip: 'Agregar actividad',
              backgroundColor: brand,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              onPressed: store.loaded && !store.busy ? _add : null,
              child: const DesignIcon('home_iconoplus', size: 26),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        height: 64,
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() {
          _tab = value;
        }),
        destinations: [
          NavigationDestination(
            icon: DesignIcon(
              'home_iconohome',
              size: 19,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            selectedIcon: DesignIcon(
              'home_iconohome',
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: DesignIcon(
              'home_iconocalendar',
              size: 19,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            selectedIcon: DesignIcon(
              'home_iconocalendar',
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Entregas',
          ),
          NavigationDestination(
            icon: DesignIcon(
              'home_iconochart',
              size: 19,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            selectedIcon: DesignIcon(
              'home_iconochart',
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Progreso',
          ),
          NavigationDestination(
            icon: DesignIcon(
              'home_iconouser',
              size: 19,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            selectedIcon: DesignIcon(
              'home_iconouser',
              size: 19,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: 'Perfil',
          ),
        ],
      ),
    ),
  );
}
