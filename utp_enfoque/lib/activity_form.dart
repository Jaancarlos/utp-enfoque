import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'activity.dart';
import 'activity_store.dart';
import 'app_theme.dart';
import 'coachmark.dart';
import 'design_widgets.dart';
import 'voice_draft.dart';
import 'voice_panel.dart';

class ActivityForm extends StatefulWidget {
  const ActivityForm({
    required this.store,
    this.activity,
    this.enableCoachmarks = true,
    super.key,
  });
  final ActivityStore store;
  final Activity? activity;
  final bool enableCoachmarks;
  @override
  State<ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<ActivityForm> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _dateText = TextEditingController();
  final _timeText = TextEditingController();
  late final String _id = widget.activity?.id ?? Activity.newId();
  String? _course;
  String _type = 'Tarea';
  String _priority = 'Media';
  DateTime? _date;
  TimeOfDay? _time;
  int _reminder = 0;
  bool _reminderNeedsReview = false;
  bool _saving = false;
  bool _leaving = false;
  bool _dirty = false;
  String? _voiceSummary;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final a = widget.activity;
    if (a != null) {
      _title.text = a.title;
      _description.text = a.description;
      _course = a.course;
      _type = a.type;
      _priority = a.priority;
      _date = a.dueAt;
      _time = TimeOfDay.fromDateTime(a.dueAt);
      _reminder = a.reminderMinutes;
    }
    _updateDateLabels();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _dateText.dispose();
    _timeText.dispose();
    super.dispose();
  }

  void _updateDateLabels() {
    _dateText.text = _date == null
        ? ''
        : DateFormat('dd/MM/yyyy').format(_date!);
    _timeText.text = _time == null
        ? ''
        : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _voice() async {
    final words = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const VoicePanel(),
    );
    if (words == null || !mounted) return;
    final draft = parseVoiceDraft(words, DateTime.now());
    setState(() {
      _dirty = true;
      if (!draft.reminderOnly) {
        _title.text = draft.title;
        if (draft.courseMentioned) _course = draft.course;
        _type = draft.type ?? 'Tarea';
        _priority = draft.priority ?? 'Media';
        _date = draft.date;
        _time = draft.hour == null
            ? null
            : TimeOfDay(hour: draft.hour!, minute: draft.minute!);
      }
      if (draft.reminderMentioned) {
        _reminder = draft.reminderMinutes ?? 0;
        _reminderNeedsReview = draft.reminderMinutes == null;
      }
      _updateDateLabels();
      var courseFeedback = 'Selecciona el curso antes de guardar.';
      if (draft.course != null) {
        courseFeedback = 'Curso identificado como ${draft.course}.';
      } else if (draft.courseMentioned) {
        courseFeedback =
            'No pudimos identificar un único curso de la lista. Selecciónalo para continuar.';
      } else if (_course != null) {
        courseFeedback = 'Se mantiene el curso que ya seleccionaste.';
      }
      if (draft.reminderOnly) {
        courseFeedback = 'Se conservan los datos de la actividad.';
      }
      final reminderFeedback = _reminderNeedsReview
          ? 'El recordatorio dictado necesita revisión. Selecciona una opción en el formulario.'
          : draft.reminderMentioned
          ? 'Recordatorio interpretado: ${reminderOptions[_reminder]}.'
          : _reminder > 0
          ? 'Se mantiene el recordatorio seleccionado: ${reminderOptions[_reminder]}.'
          : '';
      _voiceSummary =
          'Reconocimos «$words». $courseFeedback $reminderFeedback Revisa los datos antes de guardar.';
    });
  }

  Future<void> _save() async {
    if (_saving || !_key.currentState!.validate()) return;
    final due = DateTime(
      _date!.year,
      _date!.month,
      _date!.day,
      _time!.hour,
      _time!.minute,
    );
    if (!due.isAfter(DateTime.now())) {
      setState(() {
        _saveError = 'La entrega debe tener una fecha y hora futuras.';
      });
      return;
    }
    if (_reminder > 0 &&
        !due.subtract(Duration(minutes: _reminder)).isAfter(DateTime.now()) &&
        widget.activity?.completed != true) {
      setState(
        () => _saveError =
            'La hora del recordatorio ya pasó. Elige una anticipación menor o cambia la fecha y hora de entrega.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    if (_reminder > 0 && widget.activity?.completed != true) {
      await widget.store.reminders?.requestAccess();
      if (!mounted) return;
      if (!due.subtract(Duration(minutes: _reminder)).isAfter(DateTime.now())) {
        setState(() {
          _saving = false;
          _saveError =
              'La hora del recordatorio ya pasó mientras revisabas los permisos. Elige una anticipación menor o cambia la entrega.';
        });
        return;
      }
    }
    final saved = await widget.store.save(
      Activity(
        id: _id,
        title: _title.text.trim(),
        course: _course!,
        type: _type,
        priority: _priority,
        dueAt: due,
        reminderMinutes: _reminder,
        description: _description.text.trim(),
        completed: widget.activity?.completed ?? false,
      ),
    );
    if (!mounted) return;
    if (saved) {
      setState(() {
        _leaving = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } else {
      setState(() {
        _saving = false;
        _saveError = widget.store.error;
      });
    }
  }

  Future<void> _leave() async {
    if (_saving) return;
    final discard =
        !_dirty ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('¿Descartar los cambios?'),
                content: const Text(
                  'Los datos de este formulario todavía no se han guardado.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Seguir editando'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            ) ==
            true;
    if (!discard || !mounted) return;
    setState(() {
      _leaving = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Widget _choices(
    String label,
    List<String> values,
    String selected,
    ValueChanged<String> onChanged,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, color: secondary),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: values
            .map(
              (value) => ChoiceChip(
                label: Text(value),
                selected: selected == value,
                showCheckmark: false,
                selectedColor: tint,
                backgroundColor: Colors.white,
                onSelected: _saving
                    ? null
                    : (_) => setState(() {
                        _dirty = true;
                        onChanged(value);
                      }),
              ),
            )
            .toList(),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _leaving,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: _saving ? null : _leave,
          icon: const DesignIcon('form_iconoback'),
        ),
        title: Text(
          widget.activity == null ? 'Nueva actividad' : 'Editar actividad',
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _key,
            onChanged: () {
              _dirty = true;
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Detalles de la actividad',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Completa los campos obligatorios (*).',
                  style: TextStyle(color: secondary),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _voice,
                  icon: const Icon(Icons.mic_none),
                  label: const Text('Dictar actividad'),
                ),
                if (_voiceSummary != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: SurfaceCard(
                        color: tint,
                        child: Text(_voiceSummary!),
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _title,
                  enabled: !_saving,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la actividad *',
                    hintText: 'Ej. Avance de Proyecto Final',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Escribe el nombre de la actividad.'
                      : v.trim().length > 60
                      ? 'Usa hasta 60 caracteres.'
                      : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey(_course),
                  initialValue: _course,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Curso *',
                    hintText: 'Selecciona el curso',
                  ),
                  icon: const DesignIcon('form_iconodown', size: 18),
                  items: courses
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (v) => setState(() {
                          _course = v;
                          _dirty = true;
                        }),
                  validator: (v) => v == null ? 'Selecciona el curso.' : null,
                ),
                const SizedBox(height: 20),
                _choices('Tipo de actividad *', activityTypes, _type, (v) {
                  _type = v;
                }),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _dateText,
                  readOnly: true,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Fecha de entrega *',
                    hintText: 'dd/mm/aaaa',
                    suffixIcon: Padding(
                      padding: EdgeInsets.all(14),
                      child: DesignIcon('form_iconocalendar', size: 18),
                    ),
                  ),
                  onTap: () async {
                    final now = DateTime.now();
                    final today = DateTime(now.year, now.month, now.day);
                    final last = DateTime(now.year + 10);
                    final selected = await showDatePicker(
                      context: context,
                      initialDate:
                          _date == null ||
                              _date!.isBefore(today) ||
                              _date!.isAfter(last)
                          ? today
                          : _date,
                      firstDate: today,
                      lastDate: last,
                    );
                    if (selected != null && mounted) {
                      setState(() {
                        _date = selected;
                        _dirty = true;
                        _updateDateLabels();
                      });
                    }
                  },
                  validator: (_) =>
                      _date == null ? 'Selecciona una fecha.' : null,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _timeText,
                  readOnly: true,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Hora de entrega *',
                    hintText: 'hh:mm',
                    suffixIcon: Padding(
                      padding: EdgeInsets.all(14),
                      child: DesignIcon('form_iconoclock', size: 18),
                    ),
                  ),
                  onTap: () async {
                    final selected = await showTimePicker(
                      context: context,
                      initialTime:
                          _time ?? const TimeOfDay(hour: 23, minute: 59),
                    );
                    if (selected != null && mounted) {
                      setState(() {
                        _time = selected;
                        _dirty = true;
                        _updateDateLabels();
                      });
                    }
                  },
                  validator: (_) =>
                      _time == null ? 'Selecciona una hora.' : null,
                ),
                const SizedBox(height: 20),
                _choices('Prioridad *', priorities, _priority, (v) {
                  _priority = v;
                }),
                const SizedBox(height: 20),
                CoachmarkAnchor(
                  preferences: widget.store.preferences,
                  owner: widget.store.reminderOwner,
                  name: 'recordatorio',
                  eyebrow: 'ANTES DE LA ENTREGA',
                  title: 'Activa un recordatorio',
                  body:
                      'Toca «Configurar» para elegir cuándo recibir un aviso antes de la entrega.',
                  arrow: 'fig_dc48d',
                  enabled: widget.enableCoachmarks,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<int>(
                        key: ValueKey(
                          'reminder-$_reminder-$_reminderNeedsReview',
                        ),
                        initialValue: _reminder,
                        isExpanded: true,
                        isDense: false,
                        decoration: InputDecoration(
                          fillColor: _reminder > 0 ? tint : Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          prefixIcon: Padding(
                            padding: EdgeInsets.all(14),
                            child: DesignIcon('form_iconobell', size: 19),
                          ),
                        ),
                        items: reminderOptions.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                            )
                            .toList(),
                        validator: (_) => _reminderNeedsReview
                            ? 'Selecciona una opción para el recordatorio dictado.'
                            : null,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() {
                                _reminder = v!;
                                _reminderNeedsReview = false;
                                _dirty = true;
                              }),
                        icon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (MediaQuery.textScalerOf(context).scale(1) < 1.4)
                              const Text(
                                'Configurar',
                                style: TextStyle(
                                  color: brand,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(width: 4),
                            const DesignIcon('form_iconochev', size: 14),
                          ],
                        ),
                        selectedItemBuilder: (context) => reminderOptions.values
                            .map(
                              (label) =>
                                  MediaQuery.textScalerOf(context).scale(1) >=
                                      1.4
                                  ? Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    )
                                  : Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          label,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const Text(
                                          'Notificación en este teléfono',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: secondary,
                                          ),
                                        ),
                                      ],
                                    ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _reminderNeedsReview
                      ? 'Indica media hora, una hora, dos horas o un día antes, o elige una opción aquí.'
                      : widget.store.reminders?.supported == true
                      ? 'Recibirás un aviso antes de la entrega. Android solicitará los permisos necesarios al guardar.'
                      : 'Los avisos se reciben en la app para Android.',
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _description,
                  enabled: !_saving,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Descripción',
                    hintText: 'Añade los detalles de la entrega',
                  ),
                ),
                if (_saveError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: InfoTile(
                        asset: 'fig_3693a',
                        title: widget.store.connectionIssue
                            ? 'Sin conexión'
                            : 'No pudimos guardar la actividad',
                        body: _saveError!,
                        color: dangerTint,
                        accent: brand,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(
                    _saving
                        ? 'Guardando…'
                        : _saveError == widget.store.error && _saveError != null
                        ? 'Reintentar guardado'
                        : 'Guardar actividad',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _saving ? null : _leave,
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
