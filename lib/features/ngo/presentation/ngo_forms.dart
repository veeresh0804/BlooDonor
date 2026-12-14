import 'package:flutter/material.dart';

import '../data/ngo_service.dart';

Future<bool?> showNgoEnrollment(BuildContext context, NgoActions actions) {
  String name = '', registration = '', city = '';
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _NgoFormDialog(
      title: 'Create your organization profile',
      saveLabel: 'Save profile',
      errorMessage: 'Could not save the organization profile. Try again.',
      onSave: () =>
          actions.enroll(name: name, registration: registration, city: city),
      fields: [
        const Text(
          'An existing administrator must verify your organization before you can publish camps or invite members.',
        ),
        _field('Organization name', 120, 2, (value) => name = value),
        _field('Registration number', 100, 2, (value) => registration = value),
        _field('City', 100, 2, (value) => city = value),
      ],
    ),
  );
}

Future<bool?> showNgoCampForm(
  BuildContext context,
  NgoActions actions,
  NgoWorkspace workspace,
  String ngoId,
) {
  String title = '', description = '', city = '', venue = '';
  DateTime? date;
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _NgoFormDialog(
      title: 'Publish a blood donation camp',
      saveLabel: 'Publish camp',
      errorMessage: 'Could not publish this camp. Check its date and details.',
      onSave: () => actions.publishCamp(
        ngoId: ngoId,
        title: title,
        description: description.isEmpty ? null : description,
        date: date!,
        city: city,
        venue: venue,
      ),
      fields: [
        const Text(
          'Camp details are visible to signed-in donors. Share public venue information only.',
        ),
        _field('Camp title', 120, 2, (value) => title = value),
        FormField<DateTime>(
          validator: (value) => value == null ? 'Choose a camp date.' : null,
          onSaved: (value) => date = value,
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  state.value == null
                      ? 'Choose camp date'
                      : MaterialLocalizations.of(
                          state.context,
                        ).formatMediumDate(state.value!),
                ),
                onPressed: () async {
                  final today = DateUtils.dateOnly(DateTime.now());
                  final picked = await showDatePicker(
                    context: state.context,
                    initialDate: state.value ?? today,
                    firstDate: today,
                    lastDate: DateTime(today.year + 1, today.month, today.day),
                  );
                  if (state.mounted && picked != null) state.didChange(picked);
                },
              ),
              if (state.errorText case final message?)
                Text(
                  message,
                  style: TextStyle(
                    color: Theme.of(state.context).colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
        _field(
          'City',
          100,
          2,
          (value) => city = value,
          initialValue: workspace.city,
        ),
        _field('Venue address', 240, 5, (value) => venue = value, maxLines: 2),
        _field(
          'Description (optional)',
          1000,
          0,
          (value) => description = value,
          maxLines: 3,
        ),
      ],
    ),
  );
}

TextFormField _field(
  String label,
  int maxLength,
  int minLength,
  ValueChanged<String> save, {
  String? initialValue,
  int maxLines = 1,
}) => TextFormField(
  decoration: InputDecoration(labelText: label),
  initialValue: initialValue,
  maxLength: maxLength,
  maxLines: maxLines,
  onSaved: (value) => save(value?.trim() ?? ''),
  validator: (value) {
    final length = value?.trim().runes.length ?? 0;
    if (length < minLength) {
      return 'Enter at least $minLength characters.';
    }
    if (length > maxLength) return 'Enter no more than $maxLength characters.';
    return null;
  },
);

class _NgoFormDialog extends StatefulWidget {
  const _NgoFormDialog({
    required this.title,
    required this.saveLabel,
    required this.errorMessage,
    required this.onSave,
    required this.fields,
  });

  final String title;
  final String saveLabel;
  final String errorMessage;
  final Future<void> Function() onSave;
  final List<Widget> fields;

  @override
  State<_NgoFormDialog> createState() => _NgoFormDialogState();
}

class _NgoFormDialogState extends State<_NgoFormDialog> {
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  bool _failed = false;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: IgnorePointer(
          ignoring: _saving,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final field in widget.fields) ...[
                field,
                const SizedBox(height: 12),
              ],
              if (_failed)
                Text(
                  widget.errorMessage,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : widget.saveLabel),
        ),
      ],
    ),
  );
}

Future<bool> confirmNgoAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;
