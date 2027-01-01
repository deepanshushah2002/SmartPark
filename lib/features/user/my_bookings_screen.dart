import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'ticket_screen.dart';

class MyBookingsScreen extends ConsumerStatefulWidget {
  const MyBookingsScreen({super.key});
  @override
  ConsumerState<MyBookingsScreen> createState() => _MyBookingsState();
}

class _MyBookingsState extends ConsumerState<MyBookingsScreen> {
  @override
  void initState() {
    super.initState();
    // Creates "upcoming" and "almost over" reminders for this user, if due.
    Future.microtask(() => ref.read(repoProvider).generateReminders());
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myBookingsProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My bookings'),
          bottom: TabBar(
            labelColor: C.primary,
            indicatorColor: C.secondary,
            unselectedLabelColor: C.onSurfaceVariant,
            labelStyle: T.label(),
            tabs: const [Tab(text: 'Upcoming'), Tab(text: 'Active'), Tab(text: 'History')],
          ),
        ),
        body: AsyncBody<List<Booking>>(
          value: async,
          onRetry: () => ref.invalidate(myBookingsProvider),
          builder: (all) {
            final upcoming = all.where((b) => b.isUpcoming).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));
            final active = all.where((b) => b.isActive).toList();
            final history = all.where((b) => !b.isUpcoming && !b.isActive).toList();
            return TabBarView(children: [
              _list(upcoming, Icons.event_available_outlined, 'No upcoming bookings', 'Find a parking location on the map and book a slot.'),
              _list(active, Icons.directions_car_outlined, 'No active parking', 'Your vehicle will show here after check-in.'),
              _list(history, Icons.history, 'No past bookings yet', 'Completed, cancelled and expired bookings are kept here.'),
            ]);
          },
        ),
      ),
    );
  }

  Widget _list(List<Booking> items, IconData icon, String title, String msg) {
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(myBookingsProvider.future),
      child: items.isEmpty
          ? ListView(children: [SizedBox(height: 360, child: EmptyState(icon: icon, title: title, message: msg))])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => BookingCard(booking: items[i]),
            ),
    );
  }
}

class BookingCard extends ConsumerWidget {
  final Booking booking;
  const BookingCard({super.key, required this.booking});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = booking;
    void open() => Navigator.push(context, MaterialPageRoute(builder: (_) => TicketScreen(bookingId: b.id)));
    return AppCard(
      onTap: open,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(b.code, style: T.mono())),
          StatusChip.of(b.displayStatus),
        ]),
        const SizedBox(height: 8),
        Text(b.locationName, style: T.title()),
        const SizedBox(height: 10),
        _row(Icons.directions_car_outlined, '${b.vehicleNumber}  •  Slot ${b.slotCode}'),
        _row(Icons.calendar_today_outlined, fmtDate(b.startTime)),
        _row(Icons.schedule, '${fmtTime(b.startTime)} → ${fmtTime(b.endTime)}'),
        const SizedBox(height: 8),
        Row(children: [
          Text(inr(b.finalAmount), style: T.h3(C.secondary)),
          const SizedBox(width: 8),
          StatusChip.of(b.paymentStatus),
        ]),
        const Divider(height: 22),
        Wrap(spacing: 4, runSpacing: 4, children: [
          _action(Icons.visibility_outlined, 'View ticket', open),
          _action(Icons.picture_as_pdf_outlined, 'PDF', () => downloadTicketPdf(context, b)),
          _action(Icons.qr_code_2, 'QR code', () => showQrDialog(context, b)),
          if (b.canCancel) _action(Icons.cancel_outlined, 'Cancel', () => cancelBookingFlow(context, ref, b), color: C.error),
        ]),
      ]),
    );
  }

  Widget _row(IconData i, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Icon(i, size: 16, color: C.outline),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: T.body(C.onSurfaceVariant))),
        ]),
      );

  Widget _action(IconData i, String label, VoidCallback onTap, {Color color = C.secondary}) => TextButton.icon(
        onPressed: onTap,
        icon: Icon(i, size: 18, color: color),
        label: Text(label, style: T.label(color)),
        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(0, 36)),
      );
}
