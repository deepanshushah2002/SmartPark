import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'ticket_screen.dart';

/// Slot availability + vehicle form + live price + payment, all in one booking page.
class BookingScreen extends ConsumerStatefulWidget {
  final ParkingLocation location;
  const BookingScreen({super.key, required this.location});
  @override
  ConsumerState<BookingScreen> createState() => _BookingState();
}

class _BookingState extends ConsumerState<BookingScreen> {
  final _form = GlobalKey<FormState>();
  final _plate = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();

  late String _vehicle;
  late DateTime _start;
  late DateTime _end;
  String? _slotId;
  String _payment = 'card';

  List<SlotState> _slots = [];
  PriceQuote? _quote;
  String? _quoteError;
  bool _loading = true;
  bool _submitting = false;
  int _req = 0;

  ParkingLocation get loc => widget.location;

  @override
  void initState() {
    super.initState();
    _vehicle = loc.supportsFour ? 'four_wheeler' : 'two_wheeler';
    _payment = loc.upiEnabled ? 'upi' : 'card';
    final n = DateTime.now().add(const Duration(minutes: 15));
    _start = DateTime(n.year, n.month, n.day, n.hour, (n.minute ~/ 15) * 15);
    _end = _start.add(const Duration(hours: 2));
    _prefill();
    _reload();
  }

  @override
  void dispose() {
    for (final c in [_plate, _model, _color, _name, _mobile, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _prefill() async {
    try {
      final p = await ref.read(repoProvider).myProfile();
      if (p == null || !mounted) return;
      if (_name.text.isEmpty) _name.text = (p['full_name'] ?? '') as String;
      if (_mobile.text.isEmpty) _mobile.text = (p['mobile'] ?? '') as String;
      if (_email.text.isEmpty) _email.text = (p['email'] ?? '') as String;
    } catch (e) {
      logError(e);
    }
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

  List<SlotState> get _mySlots => _slots.where((s) => s.vehicleType == _vehicle).toList();

  Duration get _duration => _end.difference(_start);

  Future<void> _pickStart() async {
    final d = await pickDateTime(context, _start);
    if (d == null) return;
    final len = _duration.inMinutes > 0 ? _duration : const Duration(hours: 1);
    setState(() {
      _start = d;
      _end = d.add(len);
    });
    _reload();
  }

  Future<void> _pickEnd() async {
    final d = await pickDateTime(context, _end, first: _start);
    if (d == null) return;
    setState(() => _end = d);
    _reload();
  }

  void _setHours(int h) {
    setState(() => _end = _start.add(Duration(hours: h)));
    _reload();
  }

  Future<void> _review() async {
    if (!_form.currentState!.validate()) return;
    final q = _quote;
    if (q == null) {
      toast(context, _quoteError ?? 'Price is not available yet', error: true);
      return;
    }
    if (_mySlots.where((s) => s.state == 'available').isEmpty) {
      toast(context, 'No slots are free for this time. Try another time.', error: true);
      return;
    }
    final slotCode = _slotId == null ? null : _slots.firstWhere((s) => s.id == _slotId).code;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: C.outlineVariant, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 14),
            Text('Booking summary', style: T.h2()),
            const SizedBox(height: 10),
            KeyValue('Parking location', loc.name, bold: true),
            KeyValue('Vehicle type', vehicleLabel(_vehicle), bold: true),
            KeyValue('Vehicle number', normalizePlate(_plate.text), mono: true),
            KeyValue('Slot', slotCode ?? 'Auto-assigned', mono: true),
            KeyValue('Entry', fmtDT(_start)),
            KeyValue('Expected exit', fmtDT(_end)),
            KeyValue('Total duration', fmtDuration(_duration.inMinutes)),
            KeyValue('Payment', paymentLabel(_payment)),
            const Divider(height: 20),
            Row(children: [
              Expanded(child: Text('Total amount', style: T.h3())),
              Text(inr(q.total), style: T.h2(C.secondary)),
            ]),
            if (_payment == 'cash' || _payment == 'upi')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _payment == 'cash'
                      ? 'Pay in cash when you arrive at the parking. Payment stays pending until then.'
                      : 'You will get a UPI QR code on the next screen. Payment shows as pending until the parking staff confirm it arrived.',
                  style: T.small(C.warning),
                ),
              ),
            const SizedBox(height: 16),
            AppButton((_payment == 'cash' || _payment == 'upi') ? 'Confirm booking' : 'Confirm & pay ${inr(q.total)}', onPressed: () => Navigator.pop(ctx, true)),
            const SizedBox(height: 8),
            AppButton('Edit details', outlined: true, onPressed: () => Navigator.pop(ctx, false)),
          ]),
        ),
      ),
    );
    if (ok == true) _submit();
  }

  /// Fills the vehicle form from a saved vehicle (number, model, colour, type).
  void _useSaved(Map<String, dynamic> v) {
    final type = v['vehicle_type'] as String;
    final changed = type != _vehicle;
    setState(() {
      _plate.text = (v['reg_number'] ?? '') as String;
      _model.text = (v['model'] ?? '') as String;
      _color.text = (v['color'] ?? '') as String;
      if (changed) {
        _vehicle = type;
        _slotId = null;
      }
    });
    if (changed) _reload();
  }

  Widget _savedVehicles() {
    final saved = (ref.watch(myVehiclesProvider).valueOrNull ?? const <Map<String, dynamic>>[])
        .where((v) => v['vehicle_type'] == 'two_wheeler' ? loc.supportsTwo : loc.supportsFour)
        .toList();
    if (saved.isEmpty) return const SizedBox.shrink();
    final current = normalizePlate(_plate.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Saved vehicles', style: T.label()),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in saved)
            ChoiceChip(
              avatar: Icon(v['vehicle_type'] == 'two_wheeler' ? Icons.two_wheeler : Icons.directions_car_outlined, size: 18),
              label: Text((v['reg_number'] ?? '') as String, style: T.mono()),
              selected: current == (v['reg_number'] ?? ''),
              onSelected: (_) => _useSaved(v),
            ),
        ]),
      ]),
    );
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      if (_payment == 'card' || _payment == 'netbanking') {
        // Simulated payment gateway. Swap this for Razorpay before going live.
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
      final b = await ref.read(repoProvider).createBooking(
        locationId: loc.id,
        slotId: _slotId,
        vehicleType: _vehicle,
        vehicleNumber: _plate.text,
        model: _model.text.trim(),
        color: _color.text.trim(),
        name: _name.text,
        mobile: _mobile.text,
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
        start: _start,
        end: _end,
        paymentMethod: _payment,
      );
      ref.invalidate(myBookingsProvider);
      ref.invalidate(myVehiclesProvider);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => TicketScreen(bookingId: b.id, justBooked: true)),
      );
    } catch (e) {
      if (mounted) {
        toast(context, errMsg(e), error: true);
        _reload();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int>>(dbTickProvider, (prev, next) {
      if (prev != null) _reload(silent: true);
    });

    final mine = _mySlots;
    final counts = SlotCounts.from(mine);

    return Scaffold(
      appBar: AppBar(title: Text(loc.name, overflow: TextOverflow.ellipsis)),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
          // ---- vehicle type
          Text('Vehicle type', style: T.h3()),
          const SizedBox(height: 10),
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

          // ---- schedule
          const SectionTitle('Parking duration'),
          Row(children: [
            Expanded(child: _dateTile('Entry', _start, _pickStart)),
            const SizedBox(width: 10),
            Expanded(child: _dateTile('Expected exit', _end, _pickEnd)),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final h in [1, 2, 3, 4, 6, 8, 12, 24])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${h}h'),
                    selected: _duration.inMinutes == h * 60,
                    selectedColor: C.secondaryContainer,
                    onSelected: (_) => _setHours(h),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.timelapse, size: 18, color: C.secondary),
            const SizedBox(width: 6),
            Text(
              _duration.inMinutes > 0
                  ? 'Duration: ${fmtDuration(_duration.inMinutes)} (${(_duration.inMinutes / 60).toStringAsFixed(1)} hours)'
                  : 'Choose a valid exit time',
              style: T.label(C.secondary),
            ),
          ]),

          // ---- slot availability
          const SectionTitle('Slot availability'),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                _count('Total', counts.total, C.primary),
                _count('Available', counts.available, C.successDot),
                _count('Occupied', counts.occupied, C.errorDot),
                _count('Reserved', counts.reserved, C.warningDot),
              ]),
              const SizedBox(height: 14),
              const SlotLegend(),
              const SizedBox(height: 14),
              if (_loading && _slots.isEmpty)
                const LoadingView()
              else if (mine.isEmpty)
                Text('No ${vehicleLabel(_vehicle).toLowerCase()} slots at this location.', style: T.body(C.onSurfaceVariant))
              else
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in mine)
                    SlotTile(
                      code: s.code,
                      state: s.state,
                      selected: _slotId == s.id,
                      onTap: () {
                        if (s.state != 'available') {
                          toast(context, 'Slot ${s.code} is ${statusLabel(s.state).toLowerCase()}. Only available slots can be booked.', error: true);
                          return;
                        }
                        setState(() => _slotId = _slotId == s.id ? null : s.id);
                      },
                    ),
                ]),
              const SizedBox(height: 12),
              Text(
                _slotId == null ? 'No slot picked: the best free slot is assigned automatically.' : 'Selected slot: ${_slots.firstWhere((s) => s.id == _slotId).code}',
                style: T.small(),
              ),
            ]),
          ),

          // ---- vehicle details
          const SectionTitle('Vehicle details'),
          _savedVehicles(),
          AppField(
            controller: _plate,
            onChanged: (_) => setState(() {}),
            label: 'Registration number',
            hint: 'DL01AB1234',
            icon: Icons.pin_outlined,
            capitalization: TextCapitalization.characters,
            validator: vPlate,
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: AppField(controller: _model, label: 'Model (optional)', hint: 'Swift', capitalization: TextCapitalization.words)),
            const SizedBox(width: 10),
            Expanded(child: AppField(controller: _color, label: 'Color (optional)', hint: 'White', capitalization: TextCapitalization.words)),
          ]),

          // ---- user details
          const SectionTitle('Your details'),
          AppField(controller: _name, label: 'Full name', icon: Icons.person_outline, capitalization: TextCapitalization.words, validator: (v) => vRequired(v, 'Name')),
          const SizedBox(height: 14),
          AppField(controller: _mobile, label: 'Mobile number', icon: Icons.phone_iphone, keyboardType: TextInputType.phone, validator: vMobile),
          const SizedBox(height: 14),
          AppField(controller: _email, label: 'Email (optional)', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: vEmailOptional),

          // ---- price
          const SectionTitle('Price breakdown'),
          _priceCard(),

          // ---- payment
          const SectionTitle('Payment method'),
          for (final m in [
            if (loc.upiEnabled) ('upi', 'UPI (pay by QR code)', Icons.qr_code_2),
            ('card', 'Credit / Debit card', Icons.credit_card),
            ('netbanking', 'Net banking', Icons.account_balance),
            if (loc.allowCash) ('cash', 'Cash at parking', Icons.payments_outlined),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                borderColor: _payment == m.$1 ? C.secondary : null,
                onTap: () => setState(() => _payment = m.$1),
                child: Row(children: [
                  Icon(m.$3, color: C.secondary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(m.$2, style: T.label())),
                  Icon(_payment == m.$1 ? Icons.radio_button_checked : Icons.radio_button_off, color: _payment == m.$1 ? C.secondary : C.outline),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Text('Card and net banking payments are simulated in this version. UPI and cash are confirmed by staff at the parking.', style: T.small()),
          const SizedBox(height: 16),
          AppButton(
            _quote == null ? 'Review booking' : 'Review booking • ${inr(_quote!.total)}',
            icon: Icons.fact_check_outlined,
            onPressed: _quote == null ? null : _review,
            loading: _submitting,
          ),
        ]),
      ),
    );
  }

  Widget _priceCard() {
    final q = _quote;
    if (q == null) {
      return AppCard(
        color: C.errorContainer,
        child: Row(children: [
          const Icon(Icons.info_outline, color: C.error),
          const SizedBox(width: 10),
          Expanded(child: Text(_quoteError ?? 'Calculating price...', style: T.body(C.error))),
        ]),
      );
    }
    return AppCard(
      child: Column(children: [
        KeyValue('Rate', '${inr(q.rate)} / hour'),
        KeyValue('Billable duration', '${q.hours} hour${q.hours == 1 ? '' : 's'}'),
        if (q.peak) KeyValue('Peak-hour pricing', '×${q.peakMultiplier}', color: C.warning),
        KeyValue('Parking charge', inr(q.base)),
        KeyValue('Taxes (${q.taxPercent.toStringAsFixed(q.taxPercent % 1 == 0 ? 0 : 1)}%)', inr(q.tax)),
        const Divider(height: 18),
        Row(children: [
          Expanded(child: Text('Total', style: T.h3())),
          Text(inr(q.total), style: T.h2(C.secondary)),
        ]),
      ]),
    );
  }

  Widget _count(String l, int v, Color c) => Expanded(
    child: Column(children: [
      Text('$v', style: T.h2(c)),
      Text(l, style: T.small()),
    ]),
  );

  Widget _dateTile(String label, DateTime d, VoidCallback onTap) => AppCard(
    padding: const EdgeInsets.all(12),
    onTap: onTap,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: T.small()),
      const SizedBox(height: 4),
      Text(fmtDay(d), style: T.label()),
      Text(fmtTime(d), style: T.h3(C.secondary)),
    ]),
  );
}
