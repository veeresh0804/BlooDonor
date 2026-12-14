import 'package:flutter/material.dart';

Future<String?> showOrganizationReviewInput(
  BuildContext context, {
  required String title,
  required String explanation,
  required String label,
  required String action,
  required int maximumLength,
  String? initialValue,
}) {
  final form = GlobalKey<FormState>();
  String? result;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(explanation),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: initialValue,
              decoration: InputDecoration(labelText: label),
              maxLength: maximumLength,
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.runes.length < 3)
                  return 'Enter at least three characters.';
                if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(text))
                  return 'Use plain text.';
                return null;
              },
              onSaved: (value) => result = value?.trim(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState?.validate() != true) return;
            form.currentState!.save();
            Navigator.of(context).pop(result);
          },
          child: Text(action),
        ),
      ],
    ),
  );
}
