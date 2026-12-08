import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../models/records.dart';
import '../providers/case_state.dart';
import '../widgets/common.dart';

class Registration extends ConsumerStatefulWidget {
  const Registration({super.key, this.staff = false, required this.onSaved});

  final bool staff;
  final VoidCallback onSaved;

  @override
  ConsumerState<Registration> createState() => _RegistrationState();
}

class _RegistrationState extends ConsumerState<Registration> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _details = TextEditingController();
  String? _category;
  String? _journey;
  String? _storage;
  String? _photoError;
  DateTime _when = DateTime.now();

  @override
  void dispose() {
    _description.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (date != null && mounted) {
      setState(
        () => _when = DateTime(
          date.year,
          date.month,
          date.day,
          _when.hour,
          _when.minute,
        ),
      );
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (time != null && mounted) {
      setState(
        () => _when = DateTime(
          _when.year,
          _when.month,
          _when.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<void> _choosePhoto(ImageSource source) async {
    setState(() => _photoError = null);
    await ref.read(photoSelectionProvider.notifier).choose(source);
  }

  Future<void> _findJourney(List<Journey> journeys) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => _JourneyFinder(journeys: journeys),
    );
    if (selected != null && mounted) {
      setState(() => _journey = selected);
    }
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    final photo = widget.staff ? ref.read(photoSelectionProvider).value : null;
    if (widget.staff && photo == null) {
      setState(() => _photoError = 'Add a photo of the recovered item.');
      return;
    }
    if (!valid) return;
    if (_when.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a time in the past.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final actions = ref.read(actionsProvider.notifier);
    final saved = widget.staff
        ? await actions.recordFind(
            FindDraft(
              category: _category!,
              description: _description.text.trim(),
              journeyId: _journey!,
              foundAt: _when,
              onBoardLocation: _details.text.trim(),
              storageLocation: _storage!,
            ),
            photo!,
          )
        : await actions.reportLoss(
            LossDraft(
              category: _category!,
              description: _description.text.trim(),
              journeyId: _journey!,
              occurredAt: _when,
              distinguishingDetails: _details.text.trim(),
            ),
          );
    if (!mounted || !saved) return;
    if (widget.staff) ref.invalidate(photoSelectionProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.staff ? 'Item recorded' : 'Report submitted'),
      ),
    );
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final journeys = ref.watch(journeysProvider);
    final transit = ref.watch(transitSourceProvider).value;
    final storage = widget.staff
        ? ref.watch(storageLocationsProvider)
        : const AsyncData(<String>[]);
    final save = ref.watch(actionsProvider);
    final photo = widget.staff
        ? ref.watch(photoSelectionProvider)
        : const AsyncData(null);
    final busy = save.isLoading || photo.isLoading;
    return AsyncContent(
      journeys,
      retry: () => ref.invalidate(journeysProvider),
      content: (journeyList) => AsyncContent(
        storage,
        retry: () => ref.invalidate(storageLocationsProvider),
        content: (locations) => FormPane(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FormSection('Item details'),
                DropdownButtonFormField<String>(
                  key: const Key('category'),
                  decoration: formField('Category'),
                  initialValue: _category,
                  items: [
                    for (final entry in categories.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: busy ? null : (value) => _category = value,
                  validator: requiredField,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('description'),
                  controller: _description,
                  decoration: formField(
                    widget.staff
                        ? 'Observed features (optional)'
                        : 'Description',
                  ).copyWith(hintText: 'Brand, colour and visible features'),
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 1200,
                  enabled: !busy,
                  validator: widget.staff ? null : requiredField,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('details'),
                  controller: _details,
                  decoration:
                      formField(
                        widget.staff
                            ? 'On-board location (optional)'
                            : 'Private distinguishing details',
                      ).copyWith(
                        hintText: widget.staff
                            ? 'For example, coach 3, overhead rack'
                            : 'For example, a patch sewn inside the bag',
                        helperText: widget.staff ? null : 'Used to verify ownership. Leave out passwords and PINs.',
                        helperMaxLines: 2,
                      ),
                  minLines: widget.staff ? 1 : 2,
                  maxLines: widget.staff ? 1 : 4,
                  maxLength: widget.staff ? 160 : 1200,
                  enabled: !busy,
                  validator: widget.staff ? null : requiredField,
                ),
                const SizedBox(height: 16),
                const FormSection('Journey and time'),
                DropdownButtonFormField<String>(
                  key: const Key('journey'),
                  isExpanded: true,
                  decoration: formField('Journey'),
                  initialValue: _journey,
                  items: [
                    for (final journey in journeyList)
                      DropdownMenuItem(
                        value: journey.id,
                        child: Text(journey.name),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _journey = value),
                  validator: requiredField,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: busy || journeyList.isEmpty
                        ? null
                        : () => _findJourney(journeyList),
                    icon: const Icon(Icons.search),
                    label: const Text('Find by line or station'),
                  ),
                ),
                if (_journey?.startsWith('demo-') == true)
                  const Text('Synthetic demo route')
                else if (transit != null &&
                    transit.journeyIds.contains(_journey))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(switch (transit.status) {
                      'expired' =>
                        'Archived Trenord schedule · through ${transit.serviceEnd}',
                      'upcoming' =>
                        'Upcoming Trenord schedule · through ${transit.serviceEnd}',
                      _ => 'Trenord schedule · through ${transit.serviceEnd}',
                    }),
                  ),
                const SizedBox(height: 16),
                Text(
                  widget.staff
                      ? 'Approximate time found'
                      : 'Approximate time lost',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : _pickDate,
                      icon: const Icon(Icons.calendar_today),
                      label: Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(_when),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _pickTime,
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        TimeOfDay.fromDateTime(_when).format(context),
                      ),
                    ),
                  ],
                ),
                if (widget.staff) ...[
                  const SizedBox(height: 20),
                  const FormSection('Storage and photo'),
                  DropdownButtonFormField<String>(
                    key: const Key('storage'),
                    isExpanded: true,
                    initialValue: _storage,
                    decoration: formField('Storage location'),
                    items: [
                      for (final location in locations)
                        DropdownMenuItem(
                          value: location,
                          child: Text(location),
                        ),
                    ],
                    onChanged: busy ? null : (value) => _storage = value,
                    validator: requiredField,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Item photo',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  if (photo.value != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Image.memory(
                        photo.value!,
                        height: 130,
                        semanticLabel: 'Selected item photo',
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => _choosePhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Use camera'),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => _choosePhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Choose photo'),
                      ),
                    ],
                  ),
                  if (photo.isLoading)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Processing photo',
                    ),
                  if (photo.hasError) ErrorPanel(photo.error!),
                  if (_photoError != null) ErrorPanel(_photoError!),
                ],
                const SizedBox(height: 20),
                if (save.hasError) ErrorPanel(save.error!),
                if (save.isLoading)
                  const LinearProgressIndicator(semanticsLabel: 'Saving'),
                FilledButton(
                  onPressed: busy ? null : _save,
                  child: Text(widget.staff ? 'Save item' : 'Submit report'),
                ),
                if (!widget.staff)
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Official Trenord help'),
                        content: const SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'For a real lost item, follow Trenord’s current '
                                'instructions. This form is for the course demonstration.',
                              ),
                              SizedBox(height: 12),
                              SelectableText(
                                'https://www.trenord.it/en/assistance/services/lost-property/',
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                    child: const Text('Help with a real lost item'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JourneyFinder extends StatefulWidget {
  const _JourneyFinder({required this.journeys});

  final List<Journey> journeys;

  @override
  State<_JourneyFinder> createState() => _JourneyFinderState();
}

class _JourneyFinderState extends State<_JourneyFinder> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = <(Journey, String, int)>[];
    for (final journey in widget.journeys) {
      final name = journey.name.toLowerCase();
      final stationMatches = _query.isEmpty
          ? ''
          : journey.stations
                .where((station) => station.toLowerCase().contains(_query))
                .take(3)
                .join(' · ');
      if (!name.contains(_query) && stationMatches.isEmpty) {
        continue;
      }
      final demo = journey.id.startsWith('demo-');
      final priority = demo ? 2 : (name.startsWith('$_query ·') ? 0 : 1);
      results.add((journey, stationMatches, priority));
    }
    results.sort((left, right) {
      final priority = left.$3.compareTo(right.$3);
      return priority == 0 ? left.$1.name.compareTo(right.$1.name) : priority;
    });
    return Dialog(
      child: SizedBox(
        width: 440,
        height: 420,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: formField('Line or station'),
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close journey finder',
                  ),
                ],
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: results.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          results.isEmpty
                              ? 'No matching journeys'
                              : 'Stations are from the published schedule.',
                        ),
                      );
                    }
                    final (journey, stationMatches, priority) =
                        results[index - 1];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(journey.name),
                      subtitle: priority == 2
                          ? const Text('Synthetic demo route')
                          : stationMatches.isEmpty
                          ? null
                          : Text(stationMatches),
                      onTap: () => Navigator.pop(context, journey.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
