import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import '../widgets/common.dart';
import '../widgets/item_details.dart';

const _candidateStatuses = {
  'suggested': 'Suggested',
  'reviewing': 'Under review',
  'rejected': 'Rejected',
  'verified': 'Verified',
  'returned': 'Returned',
};

const _deliveryStatuses = {
  'pending': 'Pending',
  'sending': 'Sending',
  'accepted': 'Accepted by email provider',
  'failed': 'Failed',
  'uncertain': 'Delivery uncertain',
  'simulated': 'Simulated',
};

class OperatorReview extends ConsumerWidget {
  const OperatorReview({super.key, required this.report});

  final LostReport report;

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    List<Candidate> candidates,
  ) async {
    final itemId = await showDialog<String>(
      context: context,
      builder: (_) => CandidateSearch(
        excluded: {for (final candidate in candidates) candidate.item.id},
      ),
    );
    if (itemId != null && context.mounted) {
      await ref
          .read(caseActionsProvider(report.id).notifier)
          .addCandidate(itemId);
    }
  }

  Future<void> _record(
    BuildContext context,
    WidgetRef ref,
    Candidate candidate,
    String action,
  ) async {
    final data = await showDialog<Json>(
      context: context,
      builder: (_) => MatchActionDialog(
        action: action,
        beforeContact: candidate.status == 'suggested',
      ),
    );
    if (data != null && context.mounted) {
      await ref
          .read(caseActionsProvider(report.id).notifier)
          .act(candidate.id, data);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = candidatesProvider(report.id);
    final result = ref.watch(provider);
    final action = ref.watch(caseActionsProvider(report.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Candidate matches',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (action.hasError) ErrorPanel(action.error!),
        if (action.isLoading)
          const LinearProgressIndicator(semanticsLabel: 'Updating case'),
        AsyncContent(
          result,
          retry: () => ref.invalidate(provider),
          content: (candidates) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (report.status == 'open')
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: action.isLoading
                        ? null
                        : () => _add(context, ref, candidates),
                    icon: const Icon(Icons.search),
                    label: const Text('Find candidate'),
                  ),
                ),
              if (candidates.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No suggested matches'),
                ),
              for (final candidate in candidates)
                CandidateCard(
                  key: ValueKey(candidate.id),
                  candidate: candidate,
                  reportStatus: report.status,
                  busy: action.isLoading,
                  record: (action) => _record(context, ref, candidate, action),
                  retry: (id) => ref
                      .read(caseActionsProvider(report.id).notifier)
                      .act(candidate.id, {
                        'action': 'retry_notification',
                        'notification_id': id,
                      }),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class CandidateCard extends StatelessWidget {
  const CandidateCard({
    super.key,
    required this.candidate,
    required this.reportStatus,
    required this.busy,
    required this.record,
    required this.retry,
  });

  final Candidate candidate;
  final String reportStatus;
  final bool busy;
  final ValueChanged<String> record;
  final ValueChanged<String> retry;

  bool get _canActOnSuggestion =>
      candidate.status == 'suggested' &&
      reportStatus == 'open' &&
      candidate.item.status == 'stored';

  bool get _isReviewing =>
      candidate.status == 'reviewing' && reportStatus == 'verifying';

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 5),
    child: ExpansionTile(
      title: Text(itemTitle(candidate.item)),
      subtitle: Text(
        '${_candidateStatuses[candidate.status] ?? candidate.status} · ${candidate.score.toStringAsFixed(0)}/100',
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      children: [
        ItemDescription(item: candidate.item),
        ItemPhoto(id: candidate.item.id),
        if (candidate.verificationNote case final note?)
          RecordDetail(label: 'Verification note', value: note),
        for (final delivery in candidate.deliveries)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  delivery.kind == 'contact'
                      ? 'Contact email'
                      : 'Collection email',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  '${_deliveryStatuses[delivery.status] ?? delivery.status} · ${delivery.attempts} ${delivery.attempts == 1 ? 'attempt' : 'attempts'}',
                ),
                if (const {
                      'pending',
                      'sending',
                      'failed',
                      'uncertain',
                    }.contains(delivery.status) &&
                    const {'reviewing', 'verified'}.contains(candidate.status))
                  TextButton(
                    onPressed: busy ? null : () => retry(delivery.id),
                    child: const Text('Retry email'),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (_canActOnSuggestion)
              FilledButton(
                onPressed: busy ? null : () => record('select'),
                child: const Text('Contact passenger'),
              ),
            if (_isReviewing)
              FilledButton(
                onPressed: busy || candidate.item.status != 'stored'
                    ? null
                    : () => record('verify'),
                child: const Text('Verify ownership'),
              ),
            if (_canActOnSuggestion || _isReviewing)
              OutlinedButton(
                onPressed: busy ? null : () => record('reject'),
                child: const Text('Reject match'),
              ),
            if (candidate.status == 'verified' &&
                reportStatus == 'ready_for_return')
              FilledButton(
                onPressed: busy ? null : () => record('close'),
                child: const Text('Confirm return'),
              ),
          ],
        ),
      ],
    ),
  );
}

class MatchActionDialog extends StatefulWidget {
  const MatchActionDialog({
    super.key,
    required this.action,
    required this.beforeContact,
  });

  final String action;
  final bool beforeContact;

  @override
  State<MatchActionDialog> createState() => _MatchActionDialogState();
}

class _MatchActionDialogState extends State<MatchActionDialog> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  final _collection = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    _collection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final verify = widget.action == 'verify';
    final reject = widget.action == 'reject';
    final (title, help, button) = switch (widget.action) {
      'select' => (
        'Contact passenger',
        'Start the ownership review and send a case update to the passenger.',
        'Send update',
      ),
      'verify' => (
        'Verify ownership',
        'Confirm the passenger’s private details before reserving the item.',
        'Save verification',
      ),
      'reject' => (
        'Reject match',
        widget.beforeContact
            ? 'The case stays open. This action sends no email.'
            : 'The case will reopen so you can review other candidates.',
        'Reject candidate',
      ),
      _ => (
        'Confirm physical return',
        'Close the case after the item has been handed back to the passenger.',
        'Close case',
      ),
    };
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(help),
            if (verify || reject) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('verification-note'),
                controller: _note,
                decoration: formField(
                  verify
                      ? 'Private verification note'
                      : 'Private rejection note (optional)',
                ),
                maxLines: 2,
                maxLength: 1200,
                validator: verify ? requiredField : null,
              ),
            ],
            if (verify) ...[
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('collection-instructions'),
                controller: _collection,
                decoration: formField('Collection instructions'),
                maxLines: 2,
                maxLength: 1200,
                validator: requiredField,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop<Json>(context, {
                'action': widget.action,
                if (_note.text.trim().isNotEmpty)
                  'verification_note': _note.text.trim(),
                if (verify) 'collection_instructions': _collection.text.trim(),
              });
            }
          },
          child: Text(button),
        ),
      ],
    );
  }
}

class CandidateSearch extends ConsumerStatefulWidget {
  const CandidateSearch({super.key, required this.excluded});

  final Set<String> excluded;

  @override
  ConsumerState<CandidateSearch> createState() => _CandidateSearchState();
}

class _CandidateSearchState extends ConsumerState<CandidateSearch> {
  final _input = TextEditingController();
  String _query = '';
  String? _selectedId;
  bool _previewPhoto = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _search() {
    FocusScope.of(context).unfocus();
    setState(() {
      _query = _input.text.trim();
      _selectedId = null;
      _previewPhoto = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = inventoryProvider((_query, ''));
    final journeys = ref.watch(journeysProvider).value;
    final eligible = ref
        .watch(provider)
        .whenData(
          (items) => items
              .where(
                (item) =>
                    item.status == 'stored' &&
                    !widget.excluded.contains(item.id),
              )
              .toList(),
        );
    final selectedId = _selectedId;
    final canAdd =
        !eligible.isLoading &&
        !eligible.hasError &&
        eligible.value?.any((item) => item.id == selectedId) == true;
    return AlertDialog(
      title: const Text('Find candidate'),
      scrollable: true,
      content: SizedBox(
        width: 460,
        height: canAdd && _previewPhoto ? 520 : 360,
        child: Column(
          children: [
            TextField(
              controller: _input,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: formField('Search inventory').copyWith(
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _search,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: AsyncContent(
                eligible,
                retry: () => ref.invalidate(provider),
                content: (items) {
                  if (items.isEmpty) {
                    return const Center(child: Text('No eligible items found'));
                  }
                  return ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, index) {
                      final item = items[index];
                      final category =
                          categories[item.category] ?? item.category;
                      return ListTile(
                        selected: item.id == selectedId,
                        title: Text(itemTitle(item)),
                        subtitle: Text(
                          '$category · ${journeyName(journeys, item.journeyId)}\n'
                          '${localTime(context, item.foundAt)} · ${item.storageLocation}',
                        ),
                        isThreeLine: true,
                        onTap: () => setState(() {
                          if (_selectedId != item.id) {
                            _selectedId = item.id;
                            _previewPhoto = false;
                          }
                        }),
                      );
                    },
                  );
                },
              ),
            ),
            if (canAdd && selectedId != null) ...[
              const Divider(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _previewPhoto = !_previewPhoto),
                  icon: Icon(
                    _previewPhoto
                        ? Icons.visibility_off_outlined
                        : Icons.photo_outlined,
                  ),
                  label: Text(_previewPhoto ? 'Hide photo' : 'Preview photo'),
                ),
              ),
              if (_previewPhoto)
                SizedBox(
                  height: 220,
                  child: SingleChildScrollView(
                    child: ItemPhoto(
                      key: ValueKey(selectedId),
                      id: selectedId,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: canAdd ? () => Navigator.pop(context, selectedId) : null,
          child: const Text('Add candidate'),
        ),
      ],
    );
  }
}
