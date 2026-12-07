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

class LostPropertyApp extends ConsumerWidget {
  const LostPropertyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final user = session.value;
    return MaterialApp(
      title: 'Lost property',
      debugShowCheckedModeBanner: false,
      theme: railTheme(),
      home: user == null
          ? const SignIn()
          : RoleHome(key: ValueKey(user.token), role: user.role),
    );
  }
}

class RoleHome extends ConsumerStatefulWidget {
  const RoleHome({super.key, required this.role});

  final Role role;

  @override
  ConsumerState<RoleHome> createState() => _RoleHomeState();
}

class _RoleHomeState extends ConsumerState<RoleHome> {
  int _tab = 0;
  int _draftGeneration = 0;
  String? _selection;

  void _openCollection() {
    setState(() {
      _draftGeneration++;
      _selection = null;
      _tab = 1;
    });
  }

  void _switchTab(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _selection = null;
      _tab = index;
    });
  }

  void _select(String? id) => setState(() => _selection = id);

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
            selected: _tab == 1 ? _selection : null,
            onSelect: _select,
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
            selected: _tab == 1 ? _selection : null,
            onSelect: _select,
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
            selected: _tab == 0 ? _selection : null,
            onSelect: _select,
          ),
          InventoryCollection(
            selected: _tab == 1 ? _selection : null,
            onSelect: _select,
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
    return PopScope<void>(
      canPop: !showDetail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && showDetail) _select(null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: showDetail
              ? BackButton(onPressed: () => _select(null))
              : null,
          bottom: const RailBand(),
          actions: [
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
                child: IndexedStack(index: _tab, children: pages),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
