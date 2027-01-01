import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'bookings_page.dart';
import 'checkin_page.dart';
import 'checkout_page.dart';
import 'customers_page.dart';
import 'locations_page.dart';
import 'overview_page.dart';
import 'pricing_page.dart';
import 'reports_page.dart';
import 'slots_page.dart';
import 'walkin_page.dart';

class _NavItem {
  final String id, label;
  final IconData icon;
  final bool staffAllowed;
  const _NavItem(this.id, this.label, this.icon, {this.staffAllowed = true});
}

const _items = [
  _NavItem('overview', 'Overview', Icons.dashboard_outlined),
  _NavItem('slots', 'Live slots', Icons.grid_view_outlined),
  _NavItem('bookings', 'Bookings', Icons.confirmation_number_outlined),
  _NavItem('walkin', 'Walk-in booking', Icons.directions_walk),
  _NavItem('checkin', 'Check-in', Icons.qr_code_scanner),
  _NavItem('checkout', 'Check-out', Icons.logout),
  _NavItem('locations', 'Parking locations', Icons.place_outlined, staffAllowed: false),
  _NavItem('pricing', 'Pricing', Icons.sell_outlined, staffAllowed: false),
  _NavItem('customers', 'Customers', Icons.people_outline, staffAllowed: false),
  _NavItem('reports', 'Reports', Icons.bar_chart, staffAllowed: false),
];

class AdminShell extends ConsumerWidget {
  final AdminProfile profile;
  const AdminShell({super.key, required this.profile});

  List<_NavItem> get _visible => _items.where((i) => !profile.isStaff || i.staffAllowed).toList();

  Widget _body(String page) {
    switch (page) {
      case 'slots':
        return SlotsPage(profile: profile);
      case 'bookings':
        return const BookingsPage();
      case 'walkin':
        return const WalkInPage();
      case 'checkin':
        return const CheckInPage();
      case 'checkout':
        return const CheckOutPage();
      case 'locations':
        return LocationsPage(profile: profile);
      case 'pricing':
        return const PricingPage();
      case 'customers':
        return const CustomersPage();
      case 'reports':
        return const ReportsPage();
      default:
        return const OverviewPage();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var page = ref.watch(adminPageProvider);
    if (!_visible.any((i) => i.id == page)) page = 'overview';
    final wide = isWide(context);
    final title = _visible.firstWhere((i) => i.id == page).label;

    return Scaffold(
      drawer: wide ? null : Drawer(backgroundColor: C.primary, child: _Sidebar(items: _visible, current: page, profile: profile, closeOnTap: true)),
      body: Row(children: [
        if (wide) SizedBox(width: 256, child: _Sidebar(items: _visible, current: page, profile: profile)),
        Expanded(
          child: Column(children: [
            _TopBar(title: title, profile: profile, showMenu: !wide),
            Expanded(child: KeyedSubtree(key: ValueKey(page), child: _body(page))),
          ]),
        ),
      ]),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  final List<_NavItem> items;
  final String current;
  final AdminProfile profile;
  final bool closeOnTap;
  const _Sidebar({required this.items, required this.current, required this.profile, this.closeOnTap = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: C.primary,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 20, 20, 24), child: Brand(light: true)),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final i in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: i.id == current ? C.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        ref.read(adminPageProvider.notifier).state = i.id;
                        if (closeOnTap) Navigator.pop(context);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(children: [
                          Icon(i.icon, size: 20, color: i.id == current ? Colors.white : C.onPrimaryContainer),
                          const SizedBox(width: 12),
                          Text(i.label, style: T.label(i.id == current ? Colors.white : C.onPrimaryContainer)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(backgroundColor: C.primaryContainer, child: Text(profile.name.isEmpty ? 'A' : profile.name[0].toUpperCase(), style: T.label(Colors.white))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(profile.name, style: T.label(Colors.white), overflow: TextOverflow.ellipsis),
                  Text(profile.roleLabel, style: T.small(C.onPrimaryContainer)),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  final String title;
  final AdminProfile profile;
  final bool showMenu;
  const _TopBar({required this.title, required this.profile, required this.showMenu});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locs = ref.watch(adminLocationsProvider).valueOrNull ?? const <ParkingLocation>[];
    final selected = ref.watch(selectedLocationProvider);
    final locked = !profile.isSuper && profile.locationId != null;

    Widget locationControl;
    if (locked) {
      final name = locs.where((l) => l.id == profile.locationId).map((l) => l.name).firstOrNull ?? 'Assigned location';
      locationControl = Chip(avatar: const Icon(Icons.place_outlined, size: 18), label: Text(name, overflow: TextOverflow.ellipsis), backgroundColor: C.surfaceLow, side: BorderSide.none);
    } else {
      locationControl = DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          isExpanded: true,
          value: locs.any((l) => l.id == selected) ? selected : null,
          icon: const Icon(Icons.expand_more),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('All locations', overflow: TextOverflow.ellipsis)),
            for (final l in locs) DropdownMenuItem<String?>(value: l.id, child: Text(l.name, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => ref.read(selectedLocationProvider.notifier).state = v,
        ),
      );
    }

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: C.outlineVariant))),
      child: Row(children: [
        if (showMenu) IconButton(onPressed: () => Scaffold.of(context).openDrawer(), icon: const Icon(Icons.menu)),
        Expanded(child: Text(title, style: T.h3(), overflow: TextOverflow.ellipsis)),
        SizedBox(width: showMenu ? 170 : 260, child: locationControl),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: 'Account',
          icon: const Icon(Icons.account_circle_outlined),
          onSelected: (v) async {
            if (v == 'logout') await ref.read(repoProvider).signOut();
          },
          itemBuilder: (_) => [
            PopupMenuItem<String>(enabled: false, child: Text('${profile.name}\n${profile.email}\n${profile.roleLabel}', style: T.small())),
            const PopupMenuDivider(),
            const PopupMenuItem<String>(value: 'logout', child: Text('Log out')),
          ],
        ),
      ]),
    );
  }
}
