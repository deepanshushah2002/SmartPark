import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});
  @override
  ConsumerState<CustomersPage> createState() => _CustomersState();
}

class _CustomersState extends ConsumerState<CustomersPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminCustomersProvider);
    return AdminPage(
      title: 'Customers',
      subtitle: 'Everyone who has booked, including walk-in customers.',
      actions: [SearchBox(controller: _search, hint: 'Name, mobile or customer ID', onChanged: (_) => setState(() {}))],
      child: AsyncBody<List<CustomerRow>>(
        value: async,
        onRetry: () => ref.invalidate(adminCustomersProvider),
        builder: (all) {
          final q = _search.text.trim().toLowerCase();
          final items = all.where((c) => q.isEmpty || '${c.name} ${c.mobile} ${c.customerId} ${c.email ?? ''}'.toLowerCase().contains(q)).toList();
          if (items.isEmpty) {
            return EmptyState(icon: Icons.people_outline, title: all.isEmpty ? 'No customers yet' : 'No matches', message: all.isEmpty ? 'Customers appear after their first booking.' : 'Try a different search.');
          }
          return TableCard(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(C.surfaceLow),
                headingTextStyle: T.labelSm(C.onSurface),
                dataTextStyle: T.body(),
                columnSpacing: 28,
                columns: const [
                  DataColumn(label: Text('Customer ID')),
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('Mobile')),
                  DataColumn(label: Text('Email')),
                  DataColumn(label: Text('Bookings'), numeric: true),
                  DataColumn(label: Text('Parking hours'), numeric: true),
                  DataColumn(label: Text('Total spent'), numeric: true),
                  DataColumn(label: Text('Last booking')),
                ],
                rows: [
                  for (final c in items)
                    DataRow(onSelectChanged: (_) => _history(c), cells: [
                      DataCell(Text(c.customerId, style: T.mono())),
                      DataCell(Text(c.name, style: T.label())),
                      DataCell(Text(c.mobile)),
                      DataCell(Text(c.email ?? '-')),
                      DataCell(Text('${c.totalBookings}')),
                      DataCell(Text(c.totalHours.toStringAsFixed(1))),
                      DataCell(Text(inr(c.totalSpent), style: T.label())),
                      DataCell(Text(c.lastBooking == null ? '-' : fmtDate(c.lastBooking!))),
                    ]),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _history(CustomerRow c) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(c.name, style: T.h2())),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
              ]),
              Text('${c.customerId} • ${c.mobile}', style: T.small()),
              const Divider(height: 24),
              Text('Booking history', style: T.h3()),
              const SizedBox(height: 8),
              Expanded(
                child: FutureBuilder<List<Booking>>(
                  future: ref.read(repoProvider).bookingsForMobile(c.mobile),
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) return const LoadingView();
                    if (snap.hasError) return ErrorView(snap.error!);
                    final list = snap.data!;
                    if (list.isEmpty) return const Center(child: Text('No bookings'));
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final b = list[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(children: [Text(b.code, style: T.mono()), const SizedBox(width: 8), StatusChip.of(b.displayStatus)]),
                          subtitle: Text('${b.locationName} • ${b.vehicleNumber}\n${fmtDT(b.startTime)} → ${fmtTime(b.endTime)}', style: T.small()),
                          isThreeLine: true,
                          trailing: Text(inr(b.finalAmount), style: T.label()),
                        );
                      },
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
