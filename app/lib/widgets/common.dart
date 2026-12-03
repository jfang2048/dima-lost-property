import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../repositories/cases_api.dart';

const wideLayout = 600.0;

String messageFor(Object error) => switch (error) {
  ApiException(status: 401) => error.message,
  ApiException(:final message) => message,
  FormatException(:final message) => message,
  _ => 'Something went wrong. Try again.',
};

class ErrorPanel extends StatelessWidget {
  const ErrorPanel(this.error, {super.key, this.retry});

  final Object error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          messageFor(error),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  );
}

class AsyncContent<T> extends StatelessWidget {
  const AsyncContent(
    this.value, {
    super.key,
    required this.content,
    required this.retry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) content;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (error, _) => Center(child: ErrorPanel(error, retry: retry)),
    data: content,
  );
}

class FormPane extends StatelessWidget {
  const FormPane({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListView(padding: const EdgeInsets.all(20), children: [child]),
    ),
  );
}

String? requiredField(String? value) =>
    (value ?? '').trim().isEmpty ? 'Required' : null;

InputDecoration formField(String label, {String? helperText}) =>
    InputDecoration(
      labelText: label,
      helperText: helperText,
      border: const OutlineInputBorder(),
    );

String localTime(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final strings = MaterialLocalizations.of(context);
  return '${strings.formatMediumDate(local)} · ${strings.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

String journeyName(List<Journey>? journeys, String id) =>
    journeys?.where((journey) => journey.id == id).firstOrNull?.name ?? id;

class RecordDetail extends StatelessWidget {
  const RecordDetail({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        Text(value),
      ],
    ),
  );
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(color: colors.onSecondaryContainer),
        ),
      ),
    );
  }
}
