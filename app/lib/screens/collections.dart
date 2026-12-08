import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/item_details.dart';
import 'edit_open_report.dart';
import 'operator_review.dart';

class CaseCollection extends ConsumerStatefulWidget {
  const CaseCollection({
    super.key,
    required this.operator,
    required this.selected,
    required this.onSelect,
  });

  final bool operator;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  ConsumerState<CaseCollection> createState() => _CaseCollectionState();
}

class _CaseCollectionState extends ConsumerState<CaseCollection> {
  String _query = '';
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final provider = reportsProvider((_query, _status));
    final result = ref.watch(provider);
    final journeys = ref.watch(journeysProvider).value;
    final selected = widget.selected;
    void refreshSelected() {
      if (selected != null) {
        ref.invalidate(reportProvider(selected));
        ref.invalidate(candidatesProvider(selected));
      }
    }

    final list = Column(
      children: [
        CollectionToolbar(
          query: _query,
          searchLabel: widget.operator ? 'Search cases' : null,
          onSearch: (query) {
            setState(() => _query = query);
            widget.onSelect(null);
          },
          onRefresh: () {
            ref.invalidate(provider);
            refreshSelected();
          },
        ),
        if (widget.operator)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: DropdownButtonFormField<String>(
              key: const Key('case-status-filter'),
              initialValue: _status,
              decoration: formField('Filter status'),
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('All statuses')),
                for (final entry in caseStatuses.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                setState(() => _status = value ?? '');
                widget.onSelect(null);
              },
            ),
          ),
        Expanded(
          child: AsyncContent(
            result,
            retainDataOnError: true,
            retry: () {
              ref.invalidate(provider);
              refreshSelected();
            },
            content: (reports) => reports.isEmpty
                ? Center(
                    child: Text(
                      _query.isEmpty && _status.isEmpty
                          ? 'No cases yet'
                          : 'No cases found',
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () async {
                      refreshSelected();
                      await AsyncValue.guard(
                        () => ref.refresh(provider.future),
                      );
                    },
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: reports.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final report = reports[index];
                        return ListTile(
                          selected: selected == report.id,
                          title: Text(
                            report.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(journeyName(journeys, report.journeyId)),
                              const SizedBox(height: 4),
                              StatusBadge(
                                caseStatuses[report.status] ?? report.status,
                                state: report.status,
                              ),
                              if (widget.operator &&
                                  report.actionableCandidateCount > 0)
                                Text(
                                  report.actionableCandidateCount == 1
                                      ? '1 candidate to review'
                                      : '${report.actionableCandidateCount} candidates to review',
                                ),
                            ],
                          ),
                          isThreeLine: true,
                          onTap: () => widget.onSelect(report.id),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
    return CollectionPanes(
      list: list,
      detail: selected == null
          ? null
          : ReportDetail(
              key: ValueKey(selected),
              id: selected,
              operator: widget.operator,
            ),
      placeholder: 'Choose a case',
    );
  }
}

class InventoryCollection extends ConsumerStatefulWidget {
  const InventoryCollection({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  ConsumerState<InventoryCollection> createState() =>
      _InventoryCollectionState();
}

class _InventoryCollectionState extends ConsumerState<InventoryCollection> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final category = ref.watch(inventoryCategoryProvider);
    final provider = inventoryProvider((_query, category.value ?? ''));
    final result = ref.watch(provider);
    final selected = widget.selected;
    void refreshSelected() {
      if (selected != null) {
        ref.invalidate(itemProvider(selected));
        ref.invalidate(itemPhotoProvider(selected));
      }
    }

    final list = Column(
      children: [
        CollectionToolbar(
          query: _query,
          searchLabel: 'Search inventory',
          onSearch: (query) {
            setState(() => _query = query);
            widget.onSelect(null);
          },
          onRefresh: () {
            ref.invalidate(provider);
            refreshSelected();
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: DropdownButtonFormField<String>(
            key: ValueKey(category.value),
            initialValue: category.value ?? '',
            decoration: formField('Filter category'),
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('All categories')),
              for (final entry in categories.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: category.isLoading
                ? null
                : (value) {
                    widget.onSelect(null);
                    ref
                        .read(inventoryCategoryProvider.notifier)
                        .setCategory(value ?? '');
                  },
          ),
        ),
        if (category.hasError)
          ErrorPanel(
            category.error!,
            retry: () => ref.invalidate(inventoryCategoryProvider),
          ),
        Expanded(
          child: AsyncContent(
            result,
            retainDataOnError: true,
            retry: () {
              ref.invalidate(provider);
              refreshSelected();
            },
            content: (items) => items.isEmpty
                ? const Center(child: Text('No items found'))
                : RefreshIndicator(
                    onRefresh: () async {
                      refreshSelected();
                      await AsyncValue.guard(
                        () => ref.refresh(provider.future),
                      );
                    },
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final item = items[index];
                        return ListTile(
                          selected: selected == item.id,
                          title: Text(
                            itemTitle(item),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.storageLocation),
                              const SizedBox(height: 4),
                              StatusBadge(
                                itemStatuses[item.status] ?? item.status,
                                state: item.status,
                              ),
                            ],
                          ),
                          isThreeLine: true,
                          onTap: () => widget.onSelect(item.id),
                        );
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
    return CollectionPanes(
      list: list,
      detail: selected == null
          ? null
          : ItemDetail(key: ValueKey(selected), id: selected),
      placeholder: 'Choose an item',
    );
  }
}

class CollectionToolbar extends StatefulWidget {
  const CollectionToolbar({
    super.key,
    this.query = '',
    this.searchLabel,
    required this.onSearch,
    required this.onRefresh,
  });

  final String query;
  final String? searchLabel;
  final ValueChanged<String> onSearch;
  final VoidCallback onRefresh;

  @override
  State<CollectionToolbar> createState() => _CollectionToolbarState();
}

class _CollectionToolbarState extends State<CollectionToolbar> {
  late final _query = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(CollectionToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query && _query.text != widget.query) {
      _query.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    FocusScope.of(context).unfocus();
    widget.onSearch(_query.text.trim());
  }

  void _clear() {
    FocusScope.of(context).unfocus();
    _query.clear();
    if (widget.query.isNotEmpty) widget.onSearch('');
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        if (widget.searchLabel != null)
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _query,
              builder: (context, value, _) {
                final canClear =
                    value.text.isNotEmpty || widget.query.isNotEmpty;
                return TextField(
                  controller: _query,
                  decoration: formField(widget.searchLabel!).copyWith(
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canClear)
                          IconButton(
                            tooltip: 'Clear search',
                            onPressed: _clear,
                            icon: const Icon(Icons.clear),
                          ),
                        IconButton(
                          tooltip: 'Search',
                          onPressed: _search,
                          icon: const Icon(Icons.search),
                        ),
                      ],
                    ),
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                );
              },
            ),
          )
        else
          const Spacer(),
        IconButton(
          tooltip: 'Refresh',
          onPressed: widget.onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );
}

class CollectionPanes extends StatelessWidget {
  const CollectionPanes({
    super.key,
    required this.list,
    required this.detail,
    required this.placeholder,
  });

  final Widget list;
  final Widget? detail;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < wideLayout) return detail ?? list;
    return Row(
      children: [
        Expanded(flex: 2, child: list),
        const VerticalDivider(width: 1),
        Expanded(flex: 3, child: detail ?? Center(child: Text(placeholder))),
      ],
    );
  }
}

class ReportDetail extends ConsumerWidget {
  const ReportDetail({super.key, required this.id, required this.operator});

  final String id;
  final bool operator;

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$label copied')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = reportProvider(id);
    return AsyncContent(
      ref.watch(provider),
      retry: () => ref.invalidate(provider),
      content: (report) => ListView(
        key: const Key('report-detail-scroll'),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge(
                    caseStatuses[report.status] ?? report.status,
                    state: report.status,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh status',
                onPressed: () {
                  ref.invalidate(provider);
                  if (operator) ref.invalidate(candidatesProvider(id));
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          RecordDetail(
            label: 'Category',
            value: categories[report.category] ?? report.category,
          ),
          RecordDetail(label: 'Description', value: report.description),
          RecordDetail(
            label: 'Journey',
            value: journeyName(
              ref.watch(journeysProvider).value,
              report.journeyId,
            ),
          ),
          RecordDetail(
            label: 'Approximate loss time',
            value: localTime(context, report.occurredAt),
          ),
          Row(
            children: [
              Expanded(
                child: RecordDetail(label: 'Case reference', value: report.id),
              ),
              IconButton(
                tooltip: 'Copy case reference',
                onPressed: () => _copy(context, 'Case reference', report.id),
                icon: const Icon(Icons.copy_outlined),
              ),
            ],
          ),
          if (!operator && report.status == 'open')
            Align(
              alignment: Alignment.centerLeft,
              child: EditOpenReportButton(report: report),
            ),
          if (report.collectionInstructions case final instructions?) ...[
            RecordDetail(label: 'Collection instructions', value: instructions),
            if (!operator && report.status == 'ready_for_return')
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      _copy(context, 'Collection instructions', instructions),
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy collection instructions'),
                ),
              ),
          ],
          if (operator) ...[
            if (report.passengerEmail case final email?)
              RecordDetail(label: 'Passenger email', value: email),
            if (report.distinguishingDetails case final details?)
              RecordDetail(
                label: 'Private distinguishing details',
                value: details,
              ),
            const Divider(height: 24),
            OperatorReview(report: report),
          ],
          if (report.timeline.isNotEmpty)
            if (operator)
              ExpansionTile(
                title: const Text('Case history'),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_CaseHistory(events: report.timeline)],
              )
            else ...[
              const Divider(height: 24),
              Text(
                'Case history',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _CaseHistory(events: report.timeline),
            ],
        ],
      ),
    );
  }
}

class _CaseHistory extends StatelessWidget {
  const _CaseHistory({required this.events});

  final List<CaseEvent> events;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: railRed, width: 2)),
    ),
    padding: const EdgeInsets.only(left: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in events)
          RecordDetail(
            label: switch (entry.event) {
              'reported' => 'Loss reported',
              'reviewing' => 'Ownership review started',
              'reopened' => 'Case reopened',
              'ready' => 'Ready for collection',
              'closed' => 'Case closed',
              _ => entry.event,
            },
            value: localTime(context, entry.occurredAt),
          ),
      ],
    ),
  );
}

class ItemDetail extends ConsumerWidget {
  const ItemDetail({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = itemProvider(id);
    return AsyncContent(
      ref.watch(provider),
      retry: () => ref.invalidate(provider),
      content: (item) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge(
                    itemStatuses[item.status] ?? item.status,
                    state: item.status,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh item',
                onPressed: () {
                  ref.invalidate(provider);
                  ref.invalidate(itemPhotoProvider(id));
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ItemDescription(item: item),
          ItemPhoto(id: id),
        ],
      ),
    );
  }
}
