import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import '../widgets/common.dart';

class EditOpenReportButton extends StatelessWidget {
  const EditOpenReportButton({super.key, required this.report});

  final LostReport report;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => _EditReportDialog(report: report),
    ),
    icon: const Icon(Icons.edit_outlined),
    label: const Text('Edit report details'),
  );
}

class _EditReportDialog extends ConsumerStatefulWidget {
  const _EditReportDialog({required this.report});

  final LostReport report;

  @override
  ConsumerState<_EditReportDialog> createState() => _EditReportDialogState();
}

class _EditReportDialogState extends ConsumerState<_EditReportDialog> {
  final _form = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.report.description,
  );
  final _clue = TextEditingController();

  @override
  void dispose() {
    _description.dispose();
    _clue.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final clue = _clue.text.trim();
    final saved = await ref
        .read(caseActionsProvider(widget.report.id).notifier)
        .correctReport({
          'description': _description.text.trim(),
          if (clue.isNotEmpty) 'private_distinguishing_details': clue,
        });
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(caseActionsProvider(widget.report.id));
    return AlertDialog(
      scrollable: true,
      title: const Text('Edit report details'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _description,
              decoration: formField('Description'),
              validator: requiredField,
              maxLength: 1200,
              maxLines: 3,
              enabled: !action.isLoading,
            ),
            TextFormField(
              controller: _clue,
              decoration: formField(
                'New private ownership clue',
              ).copyWith(helperText: 'Leave blank to keep your current clue.'),
              maxLength: 1200,
              maxLines: 3,
              enabled: !action.isLoading,
            ),
            if (action.hasError) ErrorPanel(action.error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: action.isLoading ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: action.isLoading ? null : _save,
          child: Text(action.isLoading ? 'Saving…' : 'Save changes'),
        ),
      ],
    );
  }
}
