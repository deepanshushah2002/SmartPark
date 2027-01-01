import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../user/ticket_pdf.dart';
import 'package:printing/printing.dart';
import 'admin_common.dart';

class BookingsPage extends ConsumerStatefulWidget {
  const BookingsPage({super.key});
  @override
  ConsumerState<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends ConsumerState<BookingsPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _time = 'all'; // all | today | yesterday | week | month
  String _kind = 'all'; // all | online | offline | active | cancelled
  late Future<List<Booking>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<List<Booking>> _fetch() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? from, to;
    switch (_time) {
      case 'today':
        from = today;
        to = today.add(const Duration(days: 1));
        break;
      case 'yesterday':
        from = today.subtract(const Duration(days: 1));
        to = today;
        break;
      case 'week':
        from = today.subtract(Duration(days: today.weekday - 1));
        break;
      case 'month':
        from = DateTime(now.year, now.month, 1);
        break;
    }
    return ref.read(repoProvider).adminBookings(
          locationId: ref.read(scopeLocationProvider),
          from: from,
          to: to,
          bookingType: _kind == 'online' || _kind == 'offline' ? _kind : null,
          status: _kind == 'active' ? 'checked_in' : (_kind == 'cancelled' ? 'cancelled' : null),
          search: _search.text,
        );
  }

  void _reload() => setState(() => _future = _fetch());

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int>>(dbTickProvider, (prev, next) {
      if (prev != null) _reload();
    });
    ref.listen<String?>(scopeLocationProvider, (_, __) => _reload());

    return AdminPage(
      title: 'Bookings',
      subtitle: 'Online and walk-in bookings in one list.',
      actions: [
        SearchBox(controller: _search, hint: 'Booking ID, name, mobile, vehicle', onChanged: _onSearch),
        AppButton('Refresh', icon: Icons.refresh, outlined: true, expand: false, onPressed: _reload),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 24, runSpacing: 10, children: [
          ChipFilter<String>(
            options: const [('all', 'All time'), ('today', 'Today'), ('yesterday', 'Yesterday'), ('week', 'This week'), ('month', 'This month')],
            value: _time,
            onChanged: (v) {
              setState(() {
                _time = v;
                _future = _fetch();
              });
            },
          ),
          ChipFilter<String>(
            options: const [('all', 'All'), ('online', 'Online'), ('offline', 'Walk-in'), ('active', 'Active'), ('cancelled', 'Cancelled')],
            value: _kind,
            onChanged: (v) {
              setState(() {
                _kind = v;
                _future = _fetch();
              });
            },
          ),
        ]),
        const SizedBox(height: 16),
        FutureBuilder<List<Booking>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingView();
            if (snap.hasError) return ErrorView(snap.error!, onRetry: _reload);
            final items = snap.data!;
            if (items.isEmpty) {
              return const EmptyState(icon: Icons.inbox_outlined, title: 'No bookings found', message: 'Try a different filter or search.');
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${items.length} booking${items.length == 1 ? '' : 's'}', style: T.small())),
              TableCard(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(C.surfaceLow),
                    headingTextStyle: T.labelSm(C.onSurface),
                    dataTextStyle: T.body(),
                    columnSpacing: 22,
                    columns: const [
                      DataColumn(label: Text('Booking ID')),
                      DataColumn(label: Text('Customer')),
                      DataColumn(label: Text('Mobile')),
                      DataColumn(label: Text('Vehicle no.')),
                      DataColumn(label: Text('Type')),
                      DataColumn(label: Text('Slot')),
                      DataColumn(label: Text('Booking type')),
                      DataColumn(label: Text('Booked on')),
                      DataColumn(label: Text('Entry')),
                      DataColumn(label: Text('Exit')),
                      DataColumn(label: Text('Amount'), numeric: true),
                      DataColumn(label: Text('Payment')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('')),
                    ],
                    rows: [
                      for (final b in items)
                        DataRow(onSelectChanged: (_) => showBookingDialog(context, ref, b, _reload), cells: [
                          DataCell(Text(b.code, style: T.mono())),
                          DataCell(Text(b.customerName)),
                          DataCell(Text(b.customerMobile)),
                          DataCell(Text(b.vehicleNumber, style: T.mono())),
                          DataCell(Text(b.vehicleType == 'two_wheeler' ? '2W' : '4W')),
                          DataCell(Text(b.slotCode, style: T.mono())),
                          DataCell(StatusChip.of(b.bookingType)),
                          DataCell(Text(fmtDate(b.createdAt))),
                          DataCell(Text(fmtDT(b.startTime))),
                          DataCell(Text(fmtDT(b.endTime))),
                          DataCell(Text(inr(b.finalAmount), style: T.label())),
                          DataCell(StatusChip.of(b.paymentStatus)),
                          DataCell(StatusChip.of(b.displayStatus)),
                          DataCell(IconButton(tooltip: 'Details', icon: const Icon(Icons.open_in_new, size: 18), onPressed: () => showBookingDialog(context, ref, b, _reload))),
                        ]),
                    ],
                  ),
                ),
              ),
            ]);
          },
        ),
      ]),
    );
  }
}

/// Booking details with the actions an admin may take (confirm payment, cancel, PDF).
Future<void> showBookingDialog(BuildContext context, WidgetRef ref, Booking b, VoidCallback onChanged) {
  return showDialog<void>(context: context, builder: (_) => _BookingDialog(booking: b, onChanged: onChanged));
}

class _BookingDialog extends ConsumerStatefulWidget {
  final Booking booking;
  final VoidCallback onChanged;
  const _BookingDialog({required this.booking, required this.onChanged});
  @override
  ConsumerState<_BookingDialog> createState() => _BookingDialogState();
}

class _BookingDialogState extends ConsumerState<_BookingDialog> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() fn, String done) async {
    setState(() => _busy = true);
    try {
      await fn();
      widget.onChanged();
      if (mounted) {
        Navigator.pop(context);
        toast(context, done);
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final canConfirm = b.paymentStatus == 'pending' && (b.status == 'confirmed' || b.status == 'checked_in');
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Booking details', style: T.h2())),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
            BookingInfo(b),
            const SizedBox(height: 14),
            if (canConfirm)
              AppButton('Mark payment received', icon: Icons.payments_outlined, loading: _busy, onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Confirm payment?',
                    message: 'Only confirm after you see ${inr(b.totalAmount)} in your bank or UPI app, or you have the cash in hand.',
                    confirmLabel: 'Payment received');
                if (ok) await _run(() => ref.read(repoProvider).confirmPayment(b.id), 'Payment confirmed');
              }),
            if (canConfirm) const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: AppButton('Ticket PDF', outlined: true, icon: Icons.picture_as_pdf_outlined, onPressed: () async {
                  try {
                    final bytes = await buildTicketPdf(b);
                    await Printing.sharePdf(bytes: bytes, filename: 'SmartPark-${b.code}.pdf');
                  } catch (e) {
                    if (context.mounted) toast(context, errMsg(e), error: true);
                  }
                }),
              ),
              if (b.canCancel) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton('Cancel booking', outlined: true, danger: true, icon: Icons.cancel_outlined, loading: _busy, onPressed: () async {
                    final ok = await confirmDialog(context,
                        title: 'Cancel booking ${b.code}?',
                        message: 'The slot becomes available again. Late cancellations of paid bookings keep the cancellation fee.',
                        confirmLabel: 'Cancel booking',
                        danger: true);
                    if (ok) await _run(() => ref.read(repoProvider).cancelBooking(b.id), 'Booking cancelled');
                  }),
                ),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
