import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../repositories/cases_api.dart';
import '../theme.dart';

const wideLayout = 600.0;

String messageFor(Object error) => switch (error) {
  ApiException(:final message) => message,
  FormatException(:final message) => message,
  String message => message,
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
    this.retainDataOnError = false,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) content;
  final VoidCallback retry;
  final bool retainDataOnError;

  @override
  Widget build(BuildContext context) {
    final error = value.error;
    final transientError =
        error is ApiException && (error.statusCode ?? 500) >= 500;
    if (retainDataOnError &&
        value.hasValue &&
        (error == null || transientError)) {
      return Column(
        children: [
          if (error != null) ErrorPanel(error, retry: retry),
          Expanded(child: content(value.requireValue)),
        ],
      );
    }
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: ErrorPanel(error, retry: retry)),
      data: content,
    );
  }
}

class FormPane extends StatelessWidget {
  const FormPane({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: railDivider),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(padding: const EdgeInsets.all(20), child: child),
          ),
        ],
      ),
    ),
  );
}

String? requiredField(String? value) =>
    (value ?? '').trim().isEmpty ? 'Required' : null;

InputDecoration formField(String label) => InputDecoration(labelText: label);

class RailBand extends StatelessWidget implements PreferredSizeWidget {
  const RailBand({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(4);

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: railRed,
    child: SizedBox(height: 4, width: double.infinity),
  );
}

class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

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
  const StatusBadge(this.label, {required this.state, super.key});

  final String label;
  final String state;

  @override
  Widget build(BuildContext context) {
    final (ink, background) = switch (state) {
      'verifying' ||
      'reserved' => (const Color(0xff674d17), const Color(0xfff8efcf)),
      'ready_for_return' => (const Color(0xff1d604a), const Color(0xffe5f2eb)),
      'closed' ||
      'returned' => (const Color(0xff4a4b50), const Color(0xffeeedf0)),
      _ => (const Color(0xff305875), const Color(0xffeaf0f5)),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 8, color: ink),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
