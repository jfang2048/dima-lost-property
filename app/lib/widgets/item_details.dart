import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import 'common.dart';

String itemTitle(FoundItem item) => item.description.isNotEmpty
    ? item.description
    : categories[item.category] ?? item.category;

class ItemDescription extends ConsumerWidget {
  const ItemDescription({super.key, required this.item});

  final FoundItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RecordDetail(
        label: 'Category',
        value: categories[item.category] ?? item.category,
      ),
      if (item.description.isNotEmpty)
        RecordDetail(label: 'Observed features', value: item.description),
      RecordDetail(
        label: 'Journey',
        value: journeyName(ref.watch(journeysProvider).value, item.journeyId),
      ),
      RecordDetail(
        label: 'Approximate time found',
        value: localTime(context, item.foundAt),
      ),
      if (item.onBoardLocation case final location?)
        RecordDetail(label: 'On-board location', value: location),
      RecordDetail(label: 'Storage location', value: item.storageLocation),
    ],
  );
}

class ItemPhoto extends ConsumerWidget {
  const ItemPhoto({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = itemPhotoProvider(id);
    return AsyncContent(
      ref.watch(photo),
      retry: () => ref.invalidate(photo),
      content: (bytes) => Image.memory(
        bytes,
        height: 200,
        fit: BoxFit.contain,
        semanticLabel: 'Recovered item photo',
      ),
    );
  }
}
