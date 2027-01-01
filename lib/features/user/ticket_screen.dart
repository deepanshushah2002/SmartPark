import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/upi.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'parking_details_screen.dart' show openMaps;
import 'ticket_pdf.dart';

final bookingProvider = FutureProvider.autoDispose.family<Booking, String>((ref, id) {
  ref.watch(dbTickProvider);
  return ref.watch(repoProvider).bookingById(id);
});

Future<void> downloadTicketPdf(BuildContext context, Booking b) async {
  try {
    final bytes = await buildTicketPdf(b);
    await Printing.sharePdf(bytes: bytes, filename: 'SmartPark-${b.code}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, 'Could not create the PDF: ${errMsg(e)}', error: true);
  }
}

Future<void> shareTicket(Booking b) {
  return Share.share(
    'SmartPark parking ticket\n'
    'Booking ID: ${b.code}\n'
    '${b.locationName}, ${b.locationAddress}\n'
    'Vehicle: ${b.vehicleNumber} (${vehicleLabel(b.vehicleType)})\n'
    'Slot: ${b.slotCode}\n'
    'Entry: ${fmtDT(b.startTime)}  Exit: ${fmtDT(b.endTime)}\n'
    'Amount: ${inr(b.finalAmount)} (${statusLabel(b.paymentStatus)})',
    subject: 'SmartPark ticket ${b.code}',
  );
}

/// Cancels after showing the cancellation policy. Returns true if cancelled.
Future<bool> cancelBookingFlow(BuildContext context, WidgetRef ref, Booking b) async {
  final repo = ref.read(repoProvider);
  String policy = 'Free cancellation up to 1 hour before entry.';
  try {
    final rule = await repo.pricing(b.locationId);
    final fee = rule?.cancellationFee ?? 0;
    final late = DateTime.now().isAfter(b.startTime.subtract(const Duration(hours: 1)));
    if (b.paymentStatus != 'paid') {
      policy = 'This booking is unpaid, so there is nothing to refund and no fee applies.';
    } else if (late && fee > 0) {
      policy = 'Entry is less than 1 hour away, so a cancellation fee of ${inr(fee)} applies. '
          'You will be refunded ${inr((b.totalAmount - fee).clamp(0, b.totalAmount))}.';
    } else {
      policy = 'You are cancelling more than 1 hour before entry, so you will get a full refund of ${inr(b.totalAmount)}.';
    }
  } catch (e) {
    logError(e);
  }
  if (!context.mounted) return false;
  final ok = await confirmDialog(
    context,
    title: 'Cancel this booking?',
    message: policy,
    confirmLabel: 'Cancel booking',
    danger: true,
  );
  if (!ok) return false;
  try {
    await repo.cancelBooking(b.id);
    ref.invalidate(myBookingsProvider);
    ref.invalidate(bookingProvider(b.id));
    if (context.mounted) toast(context, 'Booking cancelled');
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errMsg(e), error: true);
    return false;
  }
}

class TicketScreen extends ConsumerWidget {
  final String bookingId;
  final bool justBooked;
  const TicketScreen({super.key, required this.bookingId, this.justBooked = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookingProvider(bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Parking ticket')),
      body: AsyncBody<Booking>(
        value: async,
        onRetry: () => ref.invalidate(bookingProvider(bookingId)),
        builder: (b) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (justBooked)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.successContainer, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.check_circle, color: C.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      b.paymentStatus == 'paid' ? 'Booking confirmed and payment received.' : 'Booking confirmed. Payment is pending.',
                      style: T.label(C.success),
                    ),
                  ),
                ]),
              ),
            if (b.awaitingUpi)
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Padding(padding: const EdgeInsets.only(bottom: 16), child: UpiPayCard(booking: b)))),
            Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: TicketCard(booking: b))),
            const SizedBox(height: 18),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: AppButton('Download PDF', icon: Icons.picture_as_pdf_outlined, onPressed: () => downloadTicketPdf(context, b))),
                    const SizedBox(width: 10),
                    Expanded(child: AppButton('Share', icon: Icons.ios_share, outlined: true, onPressed: () => shareTicket(b))),
                  ]),
                  const SizedBox(height: 10),
                  if (b.locationLat != null)
                    AppButton('Get directions', icon: Icons.directions, outlined: true, onPressed: () => openMaps(context, b.locationLat!, b.locationLng!, directions: true)),
                  if (b.canCancel) ...[
                    const SizedBox(height: 10),
                    AppButton('Cancel booking', icon: Icons.cancel_outlined, outlined: true, danger: true, onPressed: () => cancelBookingFlow(context, ref, b)),
                  ],
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Event-style ticket: navy header, perforated divider, QR code.
class TicketCard extends StatelessWidget {
  final Booking booking;
  const TicketCard({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: kShadowDeep),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          color: Colors.white,
          child: Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [C.primary, C.primaryContainer], begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Brand(light: true, size: 30),
                  _statusPill(b.displayStatus),
                ]),
                const SizedBox(height: 18),
                Text(b.locationName, style: T.h2(Colors.white)),
                const SizedBox(height: 4),
                Text(b.locationAddress, style: T.body(C.onPrimaryContainer)),
                const SizedBox(height: 14),
                Row(children: [
                  _slotBadge(b.slotCode),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('BOOKING ID', style: T.labelSm(C.onPrimaryContainer)),
                      SelectableText(b.code, style: T.monoLg(Colors.white)),
                    ]),
                  ),
                ]),
              ]),
            ),
            _Perforation(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.outlineVariant)),
                  child: QrImageView(data: b.qrData, size: 180, padding: EdgeInsets.zero, backgroundColor: Colors.white),
                ),
                const SizedBox(height: 8),
                Text('Show this QR code at entry and exit', style: T.small()),
                const SizedBox(height: 14),
                KeyValue('Name', b.customerName, bold: true),
                KeyValue('Mobile', b.customerMobile),
                KeyValue('Vehicle', '${b.vehicleNumber}  •  ${vehicleLabel(b.vehicleType)}', mono: true),
                KeyValue('Booking date', fmtDate(b.createdAt)),
                KeyValue('Entry', fmtDT(b.startTime)),
                KeyValue('Expected exit', fmtDT(b.endTime)),
                if (b.checkedInAt != null) KeyValue('Checked in', fmtDT(b.checkedInAt!)),
                if (b.checkedOutAt != null) KeyValue('Checked out', fmtDT(b.checkedOutAt!)),
                const Divider(height: 20),
                Row(children: [
                  Expanded(child: Text('Amount', style: T.h3())),
                  Text(inr(b.finalAmount), style: T.h2(C.secondary)),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Text('Payment', style: T.body(C.onSurfaceVariant)),
                  const Spacer(),
                  StatusChip.of(b.paymentStatus),
                ]),
                const SizedBox(height: 14),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _statusPill(String s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
        child: Text(statusLabel(s).toUpperCase(), style: T.labelSm(Colors.white)),
      );

  Widget _slotBadge(String code) => Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('SLOT', style: T.labelSm(C.outline).copyWith(fontSize: 9)),
          Text(code, style: T.monoLg(C.primary)),
        ]),
      );
}

class _Perforation extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: LayoutBuilder(builder: (_, c) {
            final n = ((c.maxWidth - 48) / 10).floor();
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [for (var i = 0; i < n; i++) Container(width: 5, height: 2, color: C.outlineVariant)],
              ),
            );
          }),
        ),
        Positioned(left: -14, top: 0, child: Container(width: 28, height: 28, decoration: const BoxDecoration(color: C.bg, shape: BoxShape.circle))),
        Positioned(right: -14, top: 0, child: Container(width: 28, height: 28, decoration: const BoxDecoration(color: C.bg, shape: BoxShape.circle))),
      ]),
    );
  }
}

Future<void> showQrDialog(BuildContext context, Booking b) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text('Ticket QR code', style: T.h3()),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        QrImageView(data: b.qrData, size: 220, backgroundColor: Colors.white),
        const SizedBox(height: 8),
        Text(b.code, style: T.monoLg()),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ),
  );
}

/// Shows a UPI QR for the parking's UPI ID. The app cannot see whether the payment went through,
/// so the booking stays "Payment pending" until staff confirm the credit.
class UpiPayCard extends StatelessWidget {
  final Booking booking;
  const UpiPayCard({super.key, required this.booking});

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final payee = (b.locationUpiName ?? '').trim().isEmpty ? b.locationName : b.locationUpiName!;
    final uri = buildUpiUri(upiId: b.locationUpiId!, payeeName: payee, amount: b.totalAmount);
    return AppCard(
      borderColor: C.secondary,
      child: Column(children: [
        Row(children: [
          const Icon(Icons.qr_code_2, color: C.secondary),
          const SizedBox(width: 8),
          Expanded(child: Text('Pay ${inr(b.totalAmount)} with UPI', style: T.h3())),
          const StatusChip('Payment pending', tone: Tone.warning),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.outlineVariant)),
          child: QrImageView(data: uri, size: 200, padding: EdgeInsets.zero, backgroundColor: Colors.white),
        ),
        const SizedBox(height: 10),
        Text(payee, style: T.label()),
        SelectableText(b.locationUpiId!, style: T.mono(C.onSurfaceVariant)),
        const SizedBox(height: 10),
        Text(
          'Scan with any UPI app, or open this QR on another phone. We cannot see your payment, '
          'so staff will confirm it at the parking. Keep your UPI app receipt.',
          style: T.small(),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}
