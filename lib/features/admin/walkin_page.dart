import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../user/ticket_screen.dart';
import 'admin_common.dart';

class WalkInPage extends ConsumerWidget {
  const WalkInPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LocationScope(builder: (context, locId, loc, picker) {
      return AdminPage(
        title: 'Walk-in booking',
        subtitle: 'For customers who arrive at the parking without a booking.',
        actions: [picker],
        child: _WalkInForm(key: ValueKey(locId), location: loc),
      );
    });
  }
}

class _WalkInForm extends ConsumerStatefulWidget {
  final ParkingLocation location;
  const _WalkInForm({super.key, required this.location});
  @override
  ConsumerState<_WalkInForm> createState() => _WalkInFormState();
}

class _WalkInFormState extends ConsumerState<_WalkInForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _plate = TextEditingController();

  late String _vehicle;
  late DateTime _start;
  late DateTime _end;
  String? _slotId;
  String _payment = 'cash';
  List<SlotState> _slots = [];
  PriceQuote? _quote;
  String? _quoteError;
  bool _loading = true, _busy = false;
  int _req = 0;
  Booking? _created;

  ParkingLocation get loc => widget.location;

  @override
  void initState() {
    super.initState();
    _vehicle = loc.supportsFour ? 'four_wheeler' : 'two_wheeler';
    _resetTimes();
    _reload();
  }

  void _resetTimes() {
    final n = DateTime.now();
    _start = DateTime(n.year, n.month, n.day, n.hour, n.minute);
    _end = _start.add(const Duration(hours: 2));
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _reload({bool silent = false}) async {
    final id = ++_req;
    if (!_end.isAfter(_start)) {
      setState(() {
        _quote = null;
        _quoteError = 'Exit time must be after entry time';
        _loading = false;
      });
      return;
    }
    if (!silent) setState(() => _loading = true);
    final repo = ref.read(repoProvider);
    try {
      final slots = await repo.slotStates(loc.id, _start, _end);
      PriceQuote? q;
      String? qe;
      try {
        q = await repo.quote(loc.id, _vehicle, _start, _end);
      } catch (e) {
        qe = errMsg(e);
      }
      if (!mounted || id != _req) return;
      setState(() {
        _slots = slots;
        _quote = q;
        _quoteError = qe;
        if (_slotId != null && !slots.any((s) => s.id == _slotId && s.state == 'available')) _slotId = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _req) return;
      setState(() {
        _quote = null;
        _quoteError = errMsg(e);
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_quote == null) {
      toast(context, _quoteError ?? 'Price is not ready', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final b = await ref.read(repoProvider).createBooking(
            locationId: loc.id,
            slotId: _slotId,
            vehicleType: _vehicle,
            vehicleNumber: _plate.text,
            name: _name.text,
            mobile: _mobile.text,
            start: _start,
            end: _end,
            paymentMethod: _payment,
            bookingType: 'offline',
          );
      if (mounted) setState(() => _created = b);
    } catch (e) {
      if (mounted) {
        toast(context, errMsg(e), error: true);
        _reload();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _another() {
    _name.clear();
    _mobile.clear();
    _plate.clear();
    setState(() {
      _created = null;
      _slotId = null;
      _resetTimes();
    });
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int>>(dbTickProvider, (prev, next) {
      if (prev != null && _created == null) _reload(silent: true);
    });

    if (_created != null) return _success(_created!);

    final free = _slots.where((s) => s.vehicleType == _vehicle && s.state == 'available').toList();

    final formCard = AppCard(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Customer & vehicle', style: T.h3()),
          const SizedBox(height: 14),
          AppField(controller: _name, label: 'Customer name', icon: Icons.person_outline, capitalization: TextCapitalization.words, validator: (v) => vRequired(v, 'Name')),
          const SizedBox(height: 14),
          AppField(controller: _mobile, label: 'Mobile number', icon: Icons.phone_iphone, keyboardType: TextInputType.phone, validator: vMobile),
          const SizedBox(height: 14),
          AppField(controller: _plate, label: 'Vehicle number', hint: 'DL01AB1234', icon: Icons.pin_outlined, capitalization: TextCapitalization.characters, validator: vPlate),
          const SizedBox(height: 14),
          Text('Vehicle type', style: T.labelSm(C.onSurface)),
          const SizedBox(height: 6),
          SegmentPicker<String>(
            options: [
              if (loc.supportsTwo) ('two_wheeler', 'Two wheeler', Icons.two_wheeler),
              if (loc.supportsFour) ('four_wheeler', 'Four wheeler', Icons.directions_car),
            ],
            value: _vehicle,
            onChanged: (v) {
              setState(() {
                _vehicle = v;
                _slotId = null;
              });
              _reload();
            },
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _timeTile('Entry time', _start, () async {
              final d = await pickDateTime(context, _start);
              if (d == null) return;
              final len = _end.difference(_start);
              setState(() {
                _start = d;
                _end = d.add(len.inMinutes > 0 ? len : const Duration(hours: 1));
              });
              _reload();
            })),
            const SizedBox(width: 10),
            Expanded(child: _timeTile('Expected exit', _end, () async {
              final d = await pickDateTime(context, _end, first: _start);
              if (d == null) return;
              setState(() => _end = d);
              _reload();
            })),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final h in [1, 2, 3, 4, 6, 8, 12, 24])
              ChoiceChip(
                label: Text('${h}h'),
                selected: _end.difference(_start).inMinutes == h * 60,
                selectedColor: C.secondaryContainer,
                onSelected: (_) {
                  setState(() => _end = _start.add(Duration(hours: h)));
                  _reload();
                },
              ),
          ]),
          const SizedBox(height: 14),
          Text('Parking slot', style: T.labelSm(C.onSurface)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.outlineVariant)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: free.any((s) => s.id == _slotId) ? _slotId : null,
                hint: const Text('Auto-assign best free slot'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Auto-assign best free slot')),
                  for (final s in free) DropdownMenuItem<String?>(value: s.id, child: Text('Slot ${s.code}')),
                ],
                onChanged: (v) => setState(() => _slotId = v),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(_loading ? 'Checking slots...' : '${free.length} free ${vehicleLabel(_vehicle).toLowerCase()} slot${free.length == 1 ? '' : 's'} for this time', style: T.small(free.isEmpty && !_loading ? C.error : C.onSurfaceVariant)),
          const SizedBox(height: 14),
          Text('Payment', style: T.labelSm(C.onSurface)),
          const SizedBox(height: 6),
          SegmentPicker<String>(
            options: [
              ('cash', 'Cash', Icons.payments_outlined),
              if (loc.upiEnabled) ('upi', 'UPI QR', Icons.qr_code_2),
            ],
            value: _payment,
            onChanged: (v) => setState(() => _payment = v),
          ),
        ]),
      ),
    );

    final summary = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Charges', style: T.h3()),
        const SizedBox(height: 10),
        if (_quote == null)
          Text(_quoteError ?? 'Calculating...', style: T.body(_quoteError == null ? C.onSurfaceVariant : C.error))
        else ...[
          KeyValue('Duration', fmtDuration(_end.difference(_start).inMinutes)),
          KeyValue('Rate', '${inr(_quote!.rate)} / hour'),
          KeyValue('Parking charge', inr(_quote!.base)),
          KeyValue('Tax (${_quote!.taxPercent.toStringAsFixed(_quote!.taxPercent % 1 == 0 ? 0 : 1)}%)', inr(_quote!.tax)),
          const Divider(height: 20),
          Row(children: [Expanded(child: Text('Total', style: T.h3())), Text(inr(_quote!.total), style: T.h1(C.secondary))]),
        ],
        const SizedBox(height: 16),
        AppButton('Create booking', icon: Icons.add_task, loading: _busy, onPressed: _quote == null || free.isEmpty ? null : _submit),
        const SizedBox(height: 8),
        Text('A ticket with a QR code is created. The booking appears in Bookings as a walk-in.', style: T.small()),
      ]),
    );

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 860) return Column(children: [formCard, const SizedBox(height: 16), summary]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 6, child: formCard),
        const SizedBox(width: 16),
        Expanded(flex: 4, child: summary),
      ]);
    });
  }

  Widget _timeTile(String label, DateTime d, VoidCallback onTap) => AppCard(
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: T.small()),
          const SizedBox(height: 4),
          Text(fmtDay(d), style: T.label()),
          Text(fmtTime(d), style: T.h3(C.secondary)),
        ]),
      );

  Widget _success(Booking first) {
    return Consumer(builder: (context, ref, _) {
      final async = ref.watch(bookingProvider(first.id));
      final b = async.valueOrNull ?? first;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: C.successContainer, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.check_circle, color: C.success),
                const SizedBox(width: 10),
                Expanded(child: Text('Walk-in booking ${b.code} created. Parking slot ${b.slotCode}.', style: T.label(C.success))),
              ]),
            ),
            const SizedBox(height: 14),
            if (b.awaitingUpi) ...[UpiPayCard(booking: b), const SizedBox(height: 12)],
            if (b.paymentStatus == 'pending')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppButton('Mark payment received', outlined: true, icon: Icons.payments_outlined, onPressed: () async {
                  final ok = await confirmDialog(context,
                      title: 'Confirm payment?',
                      message: b.paymentMethod == 'cash' ? 'Confirm that you have received ${inr(b.totalAmount)} in cash.' : 'Only confirm after you see ${inr(b.totalAmount)} in your bank or UPI app.',
                      confirmLabel: 'Payment received');
                  if (!ok) return;
                  try {
                    await ref.read(repoProvider).confirmPayment(b.id);
                    ref.invalidate(bookingProvider(b.id));
                    if (context.mounted) toast(context, 'Payment confirmed');
                  } catch (e) {
                    if (context.mounted) toast(context, errMsg(e), error: true);
                  }
                }),
              ),
            TicketCard(booking: b),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: AppButton('Ticket PDF', outlined: true, icon: Icons.picture_as_pdf_outlined, onPressed: () => downloadTicketPdf(context, b))),
              const SizedBox(width: 10),
              Expanded(child: AppButton('New walk-in', icon: Icons.add, onPressed: _another)),
            ]),
          ]),
        ),
      );
    });
  }
}
