import 'package:flutter/material.dart';
import 'package:promoter_admin/src/services/day_date_alignment.dart';
import 'package:promoter_admin/src/theme/app_theme.dart';

class ScheduleDaysEdit {
  const ScheduleDaysEdit({required this.days, required this.dates});

  final List<String> days;
  final List<String> dates;
}

/// Edit schedule locations. Saving returns the new location list.
Future<List<String>?> showScheduleLocationsDialog({
  required BuildContext context,
  required List<String> venues,
}) {
  return showDialog<List<String>>(
    context: context,
    builder: (context) => ScheduleLocationsDialog(venues: venues),
  );
}

/// Edit Day/Date pairs. Saving returns the new Day and Date lists.
Future<ScheduleDaysEdit?> showScheduleDaysDialog({
  required BuildContext context,
  required List<String> days,
  required List<String> dates,
}) {
  return showDialog<ScheduleDaysEdit>(
    context: context,
    builder: (context) => ScheduleDaysDialog(days: days, dates: dates),
  );
}

class ScheduleLocationsDialog extends StatefulWidget {
  const ScheduleLocationsDialog({super.key, required this.venues});

  final List<String> venues;

  @override
  State<ScheduleLocationsDialog> createState() =>
      _ScheduleLocationsDialogState();
}

class _ScheduleLocationsDialogState extends State<ScheduleLocationsDialog> {
  late List<String> _venues;
  final _venue = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _venues = DayDateAlignment.meaningful(widget.venues);
  }

  @override
  void dispose() {
    _venue.dispose();
    super.dispose();
  }

  void _addVenue() {
    final name = _venue.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a location name.');
      return;
    }
    final exists = _venues.any(
      (venue) => venue.toLowerCase() == name.toLowerCase(),
    );
    if (exists) {
      setState(() => _error = '$name is already in the location list.');
      return;
    }
    setState(() {
      _venues = [..._venues, name];
      _venue.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Locations'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _venues.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(_venues[i])),
                      IconButton(
                        tooltip: 'Delete location',
                        onPressed: () => setState(() {
                          _venues = [..._venues]..removeAt(i);
                          _error = null;
                        }),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _venue,
                      decoration: const InputDecoration(
                        hintText: 'New location',
                      ),
                      onSubmitted: (_) => _addVenue(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: _addVenue, child: const Text('Add')),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.errorText),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _venues),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Paired Day Label and Date editor used by Settings and the Days dialog.
class ScheduleDaysEditor extends StatefulWidget {
  const ScheduleDaysEditor({
    super.key,
    required this.days,
    required this.dates,
    this.onChanged,
    this.enabled = true,
  });

  final List<String> days;
  final List<String> dates;
  final VoidCallback? onChanged;
  final bool enabled;

  @override
  State<ScheduleDaysEditor> createState() => ScheduleDaysEditorState();
}

class ScheduleDaysEditorState extends State<ScheduleDaysEditor> {
  late List<String> _days;
  late List<String> _dates;
  final _day = TextEditingController();
  final _firstDate = TextEditingController();
  final _dayFields = <TextEditingController>[];
  final _dateFields = <TextEditingController>[];
  String? _error;

  String? get error => _error;

  bool get hasPendingFirstDay =>
      _days.isEmpty &&
      (_day.text.trim().isNotEmpty || _firstDate.text.trim().isNotEmpty);

  List<String> get draftDays => DayDateAlignment.normalizeDays(_currentDays());

  List<String> get draftDates =>
      DayDateAlignment.normalizeDates(_currentDates());

  @override
  void initState() {
    super.initState();
    _day.addListener(_notifyChanged);
    _firstDate.addListener(_notifyChanged);
    _load(widget.days, widget.dates);
  }

  @override
  void dispose() {
    _day.removeListener(_notifyChanged);
    _firstDate.removeListener(_notifyChanged);
    _day.dispose();
    _firstDate.dispose();
    _disposePairFields();
    super.dispose();
  }

  void replace(List<String> days, List<String> dates) {
    setState(() {
      _load(days, dates);
      _day.clear();
      _firstDate.clear();
      _error = null;
    });
  }

  /// Apply pending edits and return the lists, or null when they are invalid.
  ScheduleDaysEdit? collect() {
    if (_days.isEmpty &&
        _day.text.trim().isNotEmpty &&
        _firstDate.text.trim().isNotEmpty) {
      _addDay(atStart: false, notify: false);
      if (_days.isEmpty) return null;
    }
    if (!_applyEditedDates()) {
      setState(() {});
      return null;
    }
    final days = DayDateAlignment.normalizeDays(_currentDays());
    final dates = DayDateAlignment.appendMissingOvernightDate(
      days: days,
      dates: DayDateAlignment.normalizeDates(_currentDates()),
    );
    final dayKeys = {for (final day in days) day.toLowerCase()};
    if (days.length != _dayFields.length || dayKeys.length != days.length) {
      setState(() => _error = 'Each Day needs a unique Day Label.');
      return null;
    }
    final errors = DayDateAlignment.validateLists(days: days, dates: dates);
    if (errors.isNotEmpty) {
      setState(() => _error = errors.first);
      return null;
    }
    return ScheduleDaysEdit(days: days, dates: dates);
  }

  void _load(List<String> days, List<String> dates) {
    _days = DayDateAlignment.normalizeDays(days);
    _dates = DayDateAlignment.appendMissingOvernightDate(
      days: _days,
      dates: DayDateAlignment.meaningful(dates),
    );
    _syncPairFields();
  }

  void _disposePairFields() {
    for (final field in _dayFields) {
      field.dispose();
    }
    for (final field in _dateFields) {
      field.dispose();
    }
    _dayFields.clear();
    _dateFields.clear();
  }

  void _syncPairFields() {
    _disposePairFields();
    for (final day in _days) {
      final field = TextEditingController(text: day);
      field.addListener(_notifyChanged);
      _dayFields.add(field);
    }
    for (final date in _dates) {
      final field = TextEditingController(text: date);
      field.addListener(_notifyChanged);
      _dateFields.add(field);
    }
  }

  void _notifyChanged() {
    final callback = widget.onChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  void _addDay({required bool atStart, bool notify = true}) {
    final next = DayDateAlignment.appendDayDate(
      days: _currentDays(),
      dates: _currentDates(),
      day: _day.text,
      firstDate: _firstDate.text,
      atStart: atStart,
    );
    if (next == null) {
      setState(() {
        _error = _days.isEmpty
            ? 'Enter a Day Label and a Date as M/D/YYYY.'
            : 'Enter a new Day Label. Day Labels must be unique.';
      });
      return;
    }
    setState(() {
      _days = next.days;
      _dates = next.dates;
      _day.clear();
      _firstDate.clear();
      _error = null;
      _syncPairFields();
    });
    if (notify) _notifyChanged();
  }

  void _removeDay(int index) {
    final next = DayDateAlignment.removeDayDate(
      days: _currentDays(),
      dates: _currentDates(),
      index: index,
    );
    if (next == null) {
      setState(() => _error = 'That Day could not be removed.');
      return;
    }
    setState(() {
      _days = next.days;
      _dates = next.dates;
      _error = null;
      _syncPairFields();
    });
    _notifyChanged();
  }

  void _shiftDate(int index) {
    final shifted = DayDateAlignment.shiftDatesKeepingConsecutive(
      dates: _currentDates(),
      index: index,
      nextDate: _dateFields[index].text,
    );
    if (shifted == null) {
      setState(() => _error = 'Enter the Date as M/D/YYYY.');
      return;
    }
    setState(() {
      _dates = shifted;
      _error = null;
      for (var i = 0; i < _dateFields.length; i++) {
        _dateFields[i].text = shifted[i];
      }
    });
    _notifyChanged();
  }

  List<String> _currentDays() => [
    for (final field in _dayFields) field.text.trim(),
  ];

  List<String> _currentDates() => [
    for (final field in _dateFields) field.text.trim(),
  ];

  bool _applyEditedDates() {
    final current = _currentDates();
    for (var i = 0; i < current.length && i < _dates.length; i++) {
      if (current[i] == _dates[i]) continue;
      final shifted = DayDateAlignment.shiftDatesKeepingConsecutive(
        dates: _dates,
        index: i,
        nextDate: current[i],
      );
      if (shifted == null) {
        _error = 'Enter the Date as M/D/YYYY.';
        return false;
      }
      _dates = shifted;
      for (var j = 0; j < _dateFields.length && j < shifted.length; j++) {
        _dateFields[j].text = shifted[j];
      }
      return true;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Each Day Label sits beside its Date. Changing a Date moves the '
          'other Dates by the same amount so they stay consecutive. '
          'The last Date is the overnight date after the final Day.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        if (_days.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'No Days yet. Enter the first Day Label and Date, then Add Day.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
        if (_days.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(child: Text('Day Label')),
                SizedBox(width: 8),
                Expanded(child: Text('Date')),
                SizedBox(width: 40),
              ],
            ),
          ),
        for (var i = 0; i < _days.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dayFields[i],
                    enabled: widget.enabled,
                    decoration: const InputDecoration(labelText: 'Day Label'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _dateFields[i],
                    enabled: widget.enabled,
                    decoration: const InputDecoration(labelText: 'Date'),
                    onEditingComplete: () => _shiftDate(i),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete Day',
                  onPressed: widget.enabled ? () => _removeDay(i) : null,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
        if (_dates.length == _days.length + 1 && _days.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Overnight',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _dateFields[_days.length],
                    enabled: widget.enabled,
                    decoration: const InputDecoration(labelText: 'Date'),
                    onEditingComplete: () => _shiftDate(_days.length),
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _day,
                enabled: widget.enabled,
                decoration: const InputDecoration(labelText: 'Day Label'),
              ),
            ),
            if (_days.isEmpty) ...[
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _firstDate,
                  enabled: widget.enabled,
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    hintText: 'M/D/YYYY',
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            if (_days.isNotEmpty)
              TextButton(
                onPressed: widget.enabled ? () => _addDay(atStart: true) : null,
                child: const Text('Add Day before'),
              ),
            TextButton(
              onPressed: widget.enabled ? () => _addDay(atStart: false) : null,
              child: Text(_days.isEmpty ? 'Add Day' : 'Add Day after'),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppColors.errorText)),
        ],
      ],
    );
  }
}

class ScheduleDaysDialog extends StatefulWidget {
  const ScheduleDaysDialog({
    super.key,
    required this.days,
    required this.dates,
  });

  final List<String> days;
  final List<String> dates;

  @override
  State<ScheduleDaysDialog> createState() => _ScheduleDaysDialogState();
}

class _ScheduleDaysDialogState extends State<ScheduleDaysDialog> {
  final _editorKey = GlobalKey<ScheduleDaysEditorState>();

  void _save() {
    final edited = _editorKey.currentState?.collect();
    if (edited == null) return;
    Navigator.pop(context, edited);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.72;
    return AlertDialog(
      backgroundColor: AppColors.panel,
      title: const Text('Days and Dates'),
      content: SizedBox(
        width: 560,
        height: height.clamp(320, 640),
        child: SingleChildScrollView(
          child: ScheduleDaysEditor(
            key: _editorKey,
            days: widget.days,
            dates: widget.dates,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
