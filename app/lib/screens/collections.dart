import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/item_details.dart';
import 'operator_review.dart';

class CaseCollection extends ConsumerStatefulWidget {
  const CaseCollection({super.key, required this.operator});

  final bool operator;

  @override
  ConsumerState<CaseCollection> createState() => _CaseCollectionState();
}

class _CaseCollectionState extends ConsumerState<CaseCollection> {
  String _query = '';
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final provider = reportsProvider(_query);
    final result = ref.watch(provider);
    final journeys = ref.watch(journeysProvider).value;
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final list = Column(
      children: [
        CollectionToolbar(
          searchLabel: widget.operator ? 'Search cases' : null,
          onSearch: (query) => setState(() {
            _query = query;
            _selected = null;
          }),
          onRefresh: () {
            ref.invalidate(provider);
            final selected = _selected;
            if (selected != null) {
              ref.invalidate(reportProvider(selected));
              ref.invalidate(candidatesProvider(selected));
            }
          },
        ),
        Expanded(
          child: AsyncContent(
            result,
            retry: () => ref.invalidate(provider),
            content: (reports) => reports.isEmpty
                ? Center(
                    child: Text(
                      _query.isEmpty ? 'No cases yet' : 'No cases found',
                    ),
                  )
                : ListView.separated(
                    itemCount: reports.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final report = reports[index];
                      return ListTile(
                        selected: _selected == report.id && wide,
                        title: Text(
                          report.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${journeyName(journeys, report.journeyId)}\n${caseStatuses[report.status] ?? report.status}',
                        ),
                        isThreeLine: true,
                        onTap: () {
                          if (wide) {
                            setState(() => _selected = report.id);
                          } else {
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    bottom: const RailBand(),
                                    title: Text(
                                      widget.operator
                                          ? 'Match review'
                                          : 'Case details',
                                    ),
                                  ),
                                  body: SafeArea(
                                    child: ReportDetail(
                                      id: report.id,
                                      operator: widget.operator,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
    return CollectionPanes(
      list: list,
      detail: _selected == null
          ? null
          : ReportDetail(
              key: ValueKey(_selected),
              id: _selected!,
              operator: widget.operator,
            ),
      placeholder: 'Choose a case',
    );
  }
}

class InventoryCollection extends ConsumerStatefulWidget {
  const InventoryCollection({super.key});

  @override
  ConsumerState<InventoryCollection> createState() =>
      _InventoryCollectionState();
}

class _InventoryCollectionState extends ConsumerState<InventoryCollection> {
  String _query = '';
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final category = ref.watch(inventoryCategoryProvider);
    final provider = inventoryProvider((_query, category.value ?? ''));
    final result = ref.watch(provider);
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final list = Column(
      children: [
        CollectionToolbar(
          searchLabel: 'Search inventory',
          onSearch: (query) => setState(() {
            _query = query;
            _selected = null;
          }),
          onRefresh: () {
            ref.invalidate(provider);
            if (_selected != null) {
              ref.invalidate(itemProvider(_selected!));
              ref.invalidate(itemPhotoProvider(_selected!));
            }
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
                    setState(() => _selected = null);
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
            retry: () => ref.invalidate(provider),
            content: (items) => items.isEmpty
                ? const Center(child: Text('No items found'))
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final item = items[index];
                      return ListTile(
                        selected: _selected == item.id && wide,
                        title: Text(
                          itemTitle(item),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${item.storageLocation}\n${itemStatuses[item.status] ?? item.status}',
                        ),
                        isThreeLine: true,
                        onTap: () {
                          if (wide) {
                            setState(() => _selected = item.id);
                          } else {
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: const Text('Item details'),
                                    bottom: const RailBand(),
                                  ),
                                  body: SafeArea(
                                    child: ItemDetail(id: item.id),
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );
    return CollectionPanes(
      list: list,
      detail: _selected == null
          ? null
          : ItemDetail(key: ValueKey(_selected), id: _selected!),
      placeholder: 'Choose an item',
    );
  }
}

class CollectionToolbar extends StatefulWidget {
  const CollectionToolbar({
    super.key,
    this.searchLabel,
    required this.onSearch,
    required this.onRefresh,
  });

  final String? searchLabel;
  final ValueChanged<String> onSearch;
  final VoidCallback onRefresh;

  @override
  State<CollectionToolbar> createState() => _CollectionToolbarState();
}

class _CollectionToolbarState extends State<CollectionToolbar> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    FocusScope.of(context).unfocus();
    widget.onSearch(_query.text.trim());
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        if (widget.searchLabel != null)
          Expanded(
            child: TextField(
              controller: _query,
              decoration: formField(widget.searchLabel!).copyWith(
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _search,
                  icon: const Icon(Icons.search),
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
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
    if (MediaQuery.sizeOf(context).width < wideLayout) return list;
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
          if (report.collectionInstructions case final instructions?)
            RecordDetail(label: 'Collection instructions', value: instructions),
          if (!operator && report.timeline.isNotEmpty) ...[
            const Divider(height: 24),
            Text(
              'Case history',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Container(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: railRed, width: 2)),
              ),
              padding: const EdgeInsets.only(left: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in report.timeline)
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
        ],
      ),
    );
  }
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
          Align(
            alignment: Alignment.centerLeft,
            child: StatusBadge(
              itemStatuses[item.status] ?? item.status,
              state: item.status,
            ),
          ),
          const SizedBox(height: 10),
          ItemDescription(item: item),
          ItemPhoto(id: id),
        ],
      ),
    );
  }
}
