import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/upi.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class CheckOutPage extends ConsumerStatefulWidget {
  const CheckOutPage({super.key});
  @override
  ConsumerState<CheckOutPage> createState() => _CheckOutState();
}

class _CheckOutState extends ConsumerState<CheckOutPage> {
  final _query = TextEditingController();
  final _filter = TextEditingController();
  Booking? _selected;
  Future<CheckoutBill>? _bill;
  CheckoutBill? _receipt;
  Booking? _receiptBooking;
  String? _error;
  bool _busy = false, _searching = false;

  @override
  void dispose() {
    _query.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _select(Booking b) {
    setState(() {
      _selected = b;
      _receipt = null;
      _error = null;
      _bill = ref.read(repoProvider).checkoutBill(b.id);
    });
  }

  Future<void> _find(String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final b = await ref.read(repoProvider).lookupBooking(text);
      if (!mounted) return;
      if (b == null) {
        setState(() => _error = 'No booking found for "${text.trim()}".');
      } else if (b.status != 'checked_in') {
        setState(() => _error = 'This booking cannot be checked out: status is ${statusLabel(b.displayStatus).toLowerCase()}. A vehicle needs a valid active check-in first.');
      } else {
        _select(b);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _scan() async {
    final code = await scanQr(context);
    if (code == null) return;
    _query.text = code.startsWith('SP:') ? code.split(':')[1] : code;
    await _find(code);
  }

  Future<void> _complete(String method) async {
    final b = _selected!;
    setState(() => _busy = true);
    try {
      final bill = await ref.read(repoProvider).checkOut(b.id, paymentMethod: method);
      ref.invalidate(parkedVehiclesProvider);
      if (mounted) {
        setState(() {
          _receipt = bill;
          _receiptBooking = b;
          _selected = null;
          _bill = null;
        });
        toast(context, 'Check-out complete. Slot ${b.slotCode} is free.');
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parked = ref.watch(parkedVehiclesProvider);

    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Find vehicle', style: T.h3()),
          const SizedBox(height: 12),
          AppButton('Scan QR ticket', icon: Icons.qr_code_scanner, onPressed: _scan),
          const SizedBox(height: 12),
          AppField(controller: _query, label: 'Booking ID or vehicle number', icon: Icons.search, capitalization: TextCapitalization.characters, onSubmitted: _find),
          const SizedBox(height: 12),
          AppButton('Find', outlined: true, loading: _searching, onPressed: () => _find(_query.text)),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(_error!, style: T.body(C.error)),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 16),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              Expanded(child: Text('Parked now', style: T.h3())),
              Text('${parked.valueOrNull?.length ?? 0} vehicles', style: T.small()),
            ]),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SearchBox(controller: _filter, hint: 'Filter list', onChanged: (_) => setState(() {}), width: double.infinity)),
          const SizedBox(height: 8),
          AsyncBody<List<Booking>>(
            value: parked,
            onRetry: () => ref.invalidate(parkedVehiclesProvider),
            builder: (list) {
              final q = _filter.text.trim().toLowerCase();
              final shown = list.where((b) => q.isEmpty || '${b.vehicleNumber} ${b.code} ${b.customerName}'.toLowerCase().contains(q)).toList();
              if (shown.isEmpty) {
                return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No vehicles are parked right now')));
              }
              return Column(children: [
                for (final b in shown)
                  ListTile(
                    selected: _selected?.id == b.id,
                    selectedTileColor: C.surfaceLow,
                    onTap: () => _select(b),
                    leading: Icon(b.vehicleType == 'two_wheeler' ? Icons.two_wheeler : Icons.directions_car, color: C.secondary),
                    title: Text(b.vehicleNumber, style: T.mono()),
                    subtitle: Text('Slot ${b.slotCode} • in ${b.checkedInAt == null ? '-' : fmtTime(b.checkedInAt!)} • due ${fmtTime(b.endTime)}', style: T.small()),
                    trailing: DateTime.now().isAfter(b.endTime) ? const StatusChip('Overstay', tone: Tone.error) : null,
                  ),
              ]);
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    ]);

    Widget right;
    if (_receipt != null) {
      right = _Receipt(bill: _receipt!, booking: _receiptBooking!, onDone: () => setState(() => _receipt = null));
    } else if (_selected != null && _bill != null) {
      right = FutureBuilder<CheckoutBill>(
        future: _bill,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const AppCard(child: LoadingView());
          if (snap.hasError) return AppCard(child: ErrorView(snap.error!, onRetry: () => _select(_selected!)));
          return _BillCard(bill: snap.data!, booking: _selected!, busy: _busy, onComplete: _complete);
        },
      );
    } else {
      right = const AppCard(child: EmptyState(icon: Icons.receipt_long_outlined, title: 'Select a vehicle', message: 'Scan a ticket, search, or tap a parked vehicle to see the final bill.'));
    }

    return AdminPage(
      title: 'Vehicle check-out',
      subtitle: 'Calculates parking time, extra hours and the final bill, then frees the slot.',
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 900) return Column(children: [left, const SizedBox(height: 16), right]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 4, child: left),
          const SizedBox(width: 16),
          Expanded(flex: 6, child: right),
        ]);
      }),
    );
  }
}

class _BillCard extends StatefulWidget {
  final CheckoutBill bill;
  final Booking booking;
  final bool busy;
  final void Function(String method) onComplete;
  const _BillCard({required this.bill, required this.booking, required this.busy, required this.onComplete});
  @override
  State<_BillCard> createState() => _BillCardState();
}

class _BillCardState extends State<_BillCard> {
  String _method = 'cash';

  @override
  Widget build(BuildContext context) {
    final b = widget.bill;
    final booking = widget.booking;
    final busy = widget.busy;
    final upiId = (booking.locationUpiId ?? '').trim();
    final canUpi = upiId.isNotEmpty;
    final method = canUpi ? _method : 'cash';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(booking.vehicleNumber, style: T.monoLg())),
          StatusChip.of(booking.paymentStatus),
        ]),
        Text('${booking.customerName} • ${booking.customerMobile} • slot ${booking.slotCode}', style: T.small()),
        const Divider(height: 24),
        KeyValue('Actual check-in', fmtDT(b.checkedInAt)),
        KeyValue('Check-out (now)', fmtDT(b.checkedOutAt)),
        KeyValue('Booked duration', fmtDuration(b.bookedMinutes)),
        KeyValue('Actual duration', fmtDuration(b.actualMinutes), bold: true),
        KeyValue('Extra duration (after grace)', b.extraMinutes == 0 ? 'None' : '${fmtDuration(b.extraMinutes)}  →  ${b.extraHours} extra hour${b.extraHours == 1 ? '' : 's'}', color: b.extraMinutes > 0 ? C.error : null),
        const Divider(height: 24),
        KeyValue('Booked amount', inr(b.bookedAmount)),
        KeyValue('Extra charges', b.extraCharge == 0 ? '₹0' : '${inr(b.extraCharge)}  (${b.extraHours} × ${inr(b.extraRate)})'),
        KeyValue('Tax on extra', inr(b.extraTax)),
        const Divider(height: 24),
        Row(children: [
          Expanded(child: Text('Final amount', style: T.h3())),
          Text(inr(b.finalAmount), style: T.h1(C.secondary)),
        ]),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: b.amountDue > 0 ? C.warningContainer : C.successContainer, borderRadius: BorderRadius.circular(12)),
          child: Text(
            b.amountDue > 0 ? 'Collect ${inr(b.amountDue)} from the customer before the vehicle leaves.' : 'Nothing more to collect. The booking is already paid in full.',
            style: T.label(b.amountDue > 0 ? C.warning : C.success),
          ),
        ),
        if (b.amountDue > 0) ...[
          const SizedBox(height: 16),
          Text('How is the customer paying?', style: T.label()),
          const SizedBox(height: 8),
          SegmentPicker<String>(
            options: [
              ('cash', 'Cash', Icons.payments_outlined),
              ('upi', 'UPI', Icons.qr_code_2),
            ],
            value: method,
            onChanged: (v) {
              if (v == 'upi' && !canUpi) {
                toast(context, 'This parking has no UPI ID yet. Add it in Locations.', error: true);
                return;
              }
              setState(() => _method = v);
            },
          ),
          if (!canUpi) ...[
            const SizedBox(height: 6),
            Text('UPI is off because this parking has no UPI ID. Add it in Locations to accept UPI.', style: T.small(C.onSurfaceVariant)),
          ],
          if (method == 'upi') ...[
            const SizedBox(height: 14),
            _UpiDueQr(
              upiId: upiId,
              payee: (booking.locationUpiName ?? '').trim().isEmpty ? booking.locationName : booking.locationUpiName!.trim(),
              amount: b.amountDue,
            ),
          ],
        ],
        const SizedBox(height: 16),
        AppButton(
          b.amountDue <= 0
              ? 'Complete check-out'
              : (method == 'upi' ? 'UPI received, complete check-out' : 'Cash collected, complete check-out'),
          icon: Icons.logout,
          loading: busy,
          onPressed: () => widget.onComplete(b.amountDue > 0 ? method : 'cash'),
        ),
      ]),
    );
  }
}

/// UPI QR for the exact amount still due. Staff confirm only after the money shows in their UPI app.
class _UpiDueQr extends StatelessWidget {
  final String upiId, payee;
  final num amount;
  const _UpiDueQr({required this.upiId, required this.payee, required this.amount});

  @override
  Widget build(BuildContext context) {
    final uri = buildUpiUri(upiId: upiId, payeeName: payee, amount: amount);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.secondary)),
      child: Column(children: [
        Text('Scan to pay ${inr(amount)}', style: T.h3()),
        const SizedBox(height: 12),
        QrImageView(data: uri, size: 200, padding: EdgeInsets.zero, backgroundColor: Colors.white),
        const SizedBox(height: 10),
        Text(payee, style: T.label()),
        SelectableText(upiId, style: T.mono(C.onSurfaceVariant)),
        const SizedBox(height: 8),
        Text(
          'The amount is filled in automatically. Press the button below only after you see the money in your UPI app. A QR on screen does not mean the customer has paid.',
          style: T.small(),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}

class _Receipt extends StatelessWidget {
  final CheckoutBill bill;
  final Booking booking;
  final VoidCallback onDone;
  const _Receipt({required this.bill, required this.booking, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      borderColor: C.successDot,
      child: Column(children: [
        const Icon(Icons.check_circle, size: 60, color: C.successDot),
        const SizedBox(height: 6),
        Text('Check-out complete', style: T.h2(C.success)),
        Text('Slot ${booking.slotCode} is available again.', style: T.body(C.onSurfaceVariant)),
        const Divider(height: 28),
        KeyValue('Vehicle', booking.vehicleNumber, mono: true),
        KeyValue('Booking ID', bill.bookingCode, mono: true),
        KeyValue('Time parked', fmtDuration(bill.actualMinutes)),
        KeyValue('Extra charges', inr(bill.extraCharge + bill.extraTax)),
        KeyValue('Final amount', inr(bill.finalAmount), bold: true),
        const SizedBox(height: 14),
        AppButton('Done', onPressed: onDone),
      ]),
    );
  }
}
