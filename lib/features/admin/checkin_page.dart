import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class CheckInPage extends ConsumerStatefulWidget {
  const CheckInPage({super.key});
  @override
  ConsumerState<CheckInPage> createState() => _CheckInState();
}

class _CheckInState extends ConsumerState<CheckInPage> {
  final _query = TextEditingController();
  Booking? _booking;
  String? _error;
  bool _searching = false, _verifying = false;
  Booking? _done;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _find(String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
      _booking = null;
      _done = null;
    });
    try {
      final b = await ref.read(repoProvider).lookupBooking(text);
      final scope = ref.read(scopeLocationProvider);
      if (!mounted) return;
      setState(() {
        if (b == null) {
          _error = 'No booking found. Check the ID, or scan the QR again.';
        } else if (scope != null && b.locationId != scope) {
          _error = 'This booking is for ${b.locationName}, not the location you are managing.';
        } else {
          _booking = b;
        }
      });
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

  Future<void> _verify() async {
    final b = _booking!;
    setState(() => _verifying = true);
    try {
      await ref.read(repoProvider).checkIn(b.id);
      final fresh = await ref.read(repoProvider).bookingById(b.id);
      ref.invalidate(parkedVehiclesProvider);
      if (mounted) {
        setState(() {
          _done = fresh;
          _booking = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = errMsg(e));
        toast(context, errMsg(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _confirmPayment() async {
    final b = _booking!;
    final ok = await confirmDialog(context,
        title: 'Confirm payment?',
        message: 'Only confirm after you see ${inr(b.totalAmount)} in your bank or UPI app, or you have the cash in hand.',
        confirmLabel: 'Payment received');
    if (!ok) return;
    try {
      await ref.read(repoProvider).confirmPayment(b.id);
      final fresh = await ref.read(repoProvider).bookingById(b.id);
      if (mounted) {
        setState(() => _booking = fresh);
        toast(context, 'Payment confirmed');
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  void _reset() {
    setState(() {
      _booking = null;
      _done = null;
      _error = null;
      _query.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final left = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Scan or search', style: T.h3()),
        const SizedBox(height: 4),
        Text('Scan the customer\'s QR ticket, or type the booking ID or vehicle number.', style: T.body(C.onSurfaceVariant)),
        const SizedBox(height: 16),
        AppButton('Scan QR ticket', icon: Icons.qr_code_scanner, onPressed: _scan),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: AppField(controller: _query, label: 'Booking ID or vehicle number', hint: 'SP261216ABCDE or DL01AB1234', icon: Icons.search, capitalization: TextCapitalization.characters, onSubmitted: _find),
          ),
        ]),
        const SizedBox(height: 14),
        AppButton('Find booking', outlined: true, loading: _searching, onPressed: () => _find(_query.text)),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.error_outline, color: C.error, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(_error!, style: T.body(C.error))),
            ]),
          ),
        ],
      ]),
    );

    final Widget right;
    if (_done != null) {
      final d = _done!;
      right = AppCard(
        borderColor: C.successDot,
        child: Column(children: [
          const Icon(Icons.check_circle, size: 64, color: C.successDot),
          const SizedBox(height: 8),
          Text('Check-in successful', style: T.h2(C.success)),
          const SizedBox(height: 4),
          Text('${d.vehicleNumber} entered at ${d.checkedInAt == null ? '' : fmtTime(d.checkedInAt!)}', style: T.body(C.onSurfaceVariant)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.successContainer, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text('Direct the driver to slot', style: T.small(C.success)),
              Text(d.slotCode, style: T.display(C.success)),
            ]),
          ),
          const SizedBox(height: 14),
          BookingInfo(d),
          const SizedBox(height: 14),
          AppButton('Next vehicle', icon: Icons.arrow_forward, onPressed: _reset),
        ]),
      );
    } else if (_booking != null) {
      final b = _booking!;
      final paymentPending = b.paymentStatus == 'pending';
      right = AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Booking found', style: T.h3()),
          const SizedBox(height: 8),
          BookingInfo(b),
          if (paymentPending)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.warningContainer, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.info_outline, color: C.warning, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text('Payment of ${inr(b.totalAmount)} is not confirmed yet.', style: T.body(C.warning))),
              ]),
            ),
          const SizedBox(height: 14),
          if (paymentPending) ...[
            AppButton('Mark payment received', outlined: true, icon: Icons.payments_outlined, onPressed: _confirmPayment),
            const SizedBox(height: 10),
          ],
          AppButton('Verify booking & check in', icon: Icons.verified_outlined, loading: _verifying, onPressed: _verify),
        ]),
      );
    } else {
      right = const AppCard(child: EmptyState(icon: Icons.qr_code_2, title: 'Waiting for a ticket', message: 'Booking details show here after you scan or search.'));
    }

    return AdminPage(
      title: 'Vehicle check-in',
      subtitle: 'Verifies the booking, then marks the slot occupied. A ticket can only be used once.',
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 860) return Column(children: [left, const SizedBox(height: 16), right]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 4, child: left),
          const SizedBox(width: 16),
          Expanded(flex: 6, child: right),
        ]);
      }),
    );
  }
}
