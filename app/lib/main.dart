import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/records.dart';
import 'providers/case_state.dart';
import 'screens/collections.dart';
import 'screens/login.dart';
import 'screens/registration.dart';
import 'theme.dart';
import 'widgets/common.dart';

void main() => runApp(const ProviderScope(child: LostPropertyApp()));

const _roleLabels = {
  Role.passenger: 'Passenger',
  Role.staff: 'Staff',
  Role.operator: 'Operator',
};

class LostPropertyApp extends ConsumerWidget {
  const LostPropertyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final user = session.value;
    return MaterialApp(
      key: ValueKey(user?.token),
      title: 'Lost property',
      debugShowCheckedModeBanner: false,
      theme: railTheme(),
      home: user == null
          ? const SignIn()
          : RoleHome(role: user.role, email: user.email),
    );
  }
}

class RoleHome extends ConsumerStatefulWidget {
  const RoleHome({super.key, required this.role, this.email = ''});

  final Role role;
  final String email;

  @override
  ConsumerState<RoleHome> createState() => _RoleHomeState();
}

class _RoleHomeState extends ConsumerState<RoleHome> {
  int _tab = 0;
  int _draftGeneration = 0;
  final _selections = <int, String?>{};
  final _openedTabs = {0};

  String? get _selection => _selections[_tab];

  void _openCollection() {
    setState(() {
      _draftGeneration++;
      _selections[1] = null;
      _openedTabs.add(1);
      _tab = 1;
    });
  }

  void _switchTab(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    if (_openedTabs.contains(index)) {
      final selected = _selections[index];
      switch ((widget.role, index)) {
        case (Role.passenger, 1) || (Role.operator, 0):
          ref.invalidate(reportsProvider);
          if (selected != null) {
            ref.invalidate(reportProvider(selected));
            if (widget.role == Role.operator) {
              ref.invalidate(candidatesProvider(selected));
            }
          }
        case (Role.staff || Role.operator, 1):
          ref.invalidate(inventoryProvider);
          if (selected != null) ref.invalidate(itemProvider(selected));
        default:
          break;
      }
    }
    setState(() {
      _openedTabs.add(index);
      _tab = index;
    });
  }

  void _selectFor(int tab, String? id) => setState(() => _selections[tab] = id);

  @override
  Widget build(BuildContext context) {
    final (destinations, pages) = switch (widget.role) {
      Role.passenger => (
        [(Icons.edit_note, 'Report loss'), (Icons.folder_outlined, 'My cases')],
        [
          Registration(
            key: ValueKey(_draftGeneration),
            onSaved: _openCollection,
          ),
          CaseCollection(
            operator: false,
            selected: _selections[1],
            onSelect: (id) => _selectFor(1, id),
          ),
        ],
      ),
      Role.staff => (
        [
          (Icons.add_a_photo_outlined, 'Record item'),
          (Icons.inventory_2_outlined, 'Inventory'),
        ],
        [
          Registration(
            key: ValueKey(_draftGeneration),
            staff: true,
            onSaved: _openCollection,
          ),
          InventoryCollection(
            selected: _selections[1],
            onSelect: (id) => _selectFor(1, id),
          ),
        ],
      ),
      Role.operator => (
        [
          (Icons.fact_check_outlined, 'Cases'),
          (Icons.inventory_2_outlined, 'Inventory'),
        ],
        [
          CaseCollection(
            operator: true,
            selected: _selections[0],
            onSelect: (id) => _selectFor(0, id),
          ),
          InventoryCollection(
            selected: _selections[1],
            onSelect: (id) => _selectFor(1, id),
          ),
        ],
      ),
    };
    final wide = MediaQuery.sizeOf(context).width >= wideLayout;
    final showDetail = !wide && _selection != null;
    final title = showDetail
        ? switch (widget.role) {
            Role.passenger => 'Case details',
            Role.operator when _tab == 0 => 'Match review',
            _ => 'Item details',
          }
        : destinations[_tab].$2;
    final roleBadge = DecoratedBox(
      key: const Key('active-role'),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white38),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          _roleLabels[widget.role]!,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return PopScope<void>(
      canPop: !showDetail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && showDetail) _selectFor(_tab, null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: showDetail
              ? BackButton(onPressed: () => _selectFor(_tab, null))
              : null,
          bottom: const RailBand(),
          actions: [
            Center(
              child: widget.email.isEmpty
                  ? roleBadge
                  : Tooltip(message: widget.email, child: roleBadge),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: ref.read(sessionProvider.notifier).signOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide || showDetail
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _switchTab,
                destinations: [
                  for (final (icon, label) in destinations)
                    NavigationDestination(icon: Icon(icon), label: label),
                ],
              ),
        body: SafeArea(
          child: Row(
            children: [
              if (wide) ...[
                NavigationRail(
                  selectedIndex: _tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: _switchTab,
                  destinations: [
                    for (final (icon, label) in destinations)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        label: Text(label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: [
                    for (var index = 0; index < pages.length; index++)
                      if (_openedTabs.contains(index))
                        pages[index]
                      else
                        const SizedBox.shrink(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
