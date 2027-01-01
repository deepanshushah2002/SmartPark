import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class PricingPage extends ConsumerWidget {
  const PricingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LocationScope(builder: (context, locId, loc, picker) {
      return AdminPage(
        title: 'Pricing',
        subtitle: 'Rates for ${loc.name}. Changes apply to new bookings straight away.',
        actions: [picker],
        child: FutureBuilder<PricingRule?>(
          key: ValueKey(locId),
          future: ref.read(repoProvider).pricing(locId),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingView();
            if (snap.hasError) return ErrorView(snap.error!);
            final rule = snap.data ?? PricingRule(locationId: locId);
            return _PricingForm(key: ValueKey(locId), rule: rule);
          },
        ),
      );
    });
  }
}

class _PricingForm extends ConsumerStatefulWidget {
  final PricingRule rule;
  const _PricingForm({super.key, required this.rule});
  @override
  ConsumerState<_PricingForm> createState() => _PricingFormState();
}

class _PricingFormState extends ConsumerState<_PricingForm> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _c = {};
  late bool _peak;
  bool _busy = false;

  PricingRule get r => widget.rule;

  String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toString();

  TextEditingController _ctl(String k, num v) => _c.putIfAbsent(k, () => TextEditingController(text: _fmt(v)));

  @override
  void initState() {
    super.initState();
    _peak = r.peakEnabled;
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _d(String k) => double.parse(_c[k]!.text.trim());
  int _i(String k) => double.parse(_c[k]!.text.trim()).round();

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_i('min') > _i('max')) {
      toast(context, 'Minimum duration cannot be more than the maximum', error: true);
      return;
    }
    final rule = PricingRule(
      locationId: r.locationId,
      twoHourly: _d('twoHourly'),
      twoDaily: _d('twoDaily'),
      twoExtra: _d('twoExtra'),
      fourHourly: _d('fourHourly'),
      fourDaily: _d('fourDaily'),
      fourExtra: _d('fourExtra'),
      minHours: _i('min'),
      maxHours: _i('max'),
      graceMinutes: _i('grace'),
      cancellationFee: _d('cancel'),
      taxPercent: _d('tax'),
      peakEnabled: _peak,
      peakStart: _i('peakStart'),
      peakEnd: _i('peakEnd'),
      peakMultiplier: _d('peakMult'),
    );
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).savePricing(rule);
      ref.invalidate(adminLocationsProvider);
      if (mounted) toast(context, 'Pricing saved. New bookings use these rates.');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _num(String key, String label, num v, {String? prefix, String? suffix, double min = 0}) {
    return AppField(
      controller: _ctl(key, v),
      label: label,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (x) => vNumber(x, min: min),
      suffix: suffix == null ? (prefix == null ? null : Padding(padding: const EdgeInsets.all(14), child: Text(prefix, style: T.label(C.outline)))) : Padding(padding: const EdgeInsets.all(14), child: Text(suffix, style: T.small())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = ResponsiveGrid(minWidth: 320, children: [
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.two_wheeler, color: C.secondary), const SizedBox(width: 8), Text('Two wheeler', style: T.h3())]),
          const SizedBox(height: 14),
          _num('twoHourly', 'Hourly price', r.twoHourly, prefix: '₹'),
          const SizedBox(height: 12),
          _num('twoDaily', 'Daily price (cap for 24 hours)', r.twoDaily, prefix: '₹'),
          const SizedBox(height: 12),
          _num('twoExtra', 'Extra-hour charge (overstay)', r.twoExtra, prefix: '₹'),
        ]),
      ),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.directions_car, color: C.secondary), const SizedBox(width: 8), Text('Four wheeler', style: T.h3())]),
          const SizedBox(height: 14),
          _num('fourHourly', 'Hourly price', r.fourHourly, prefix: '₹'),
          const SizedBox(height: 12),
          _num('fourDaily', 'Daily price (cap for 24 hours)', r.fourDaily, prefix: '₹'),
          const SizedBox(height: 12),
          _num('fourExtra', 'Extra-hour charge (overstay)', r.fourExtra, prefix: '₹'),
        ]),
      ),
    ]);

    final rules = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Booking rules', style: T.h3()),
        const SizedBox(height: 14),
        ResponsiveGrid(minWidth: 200, children: [
          _num('min', 'Minimum duration', r.minHours, suffix: 'hours', min: 1),
          _num('max', 'Maximum duration', r.maxHours, suffix: 'hours', min: 1),
          _num('grace', 'Grace period', r.graceMinutes, suffix: 'minutes'),
          _num('cancel', 'Cancellation fee', r.cancellationFee, prefix: '₹'),
          _num('tax', 'Tax', r.taxPercent, suffix: '%'),
        ]),
        const SizedBox(height: 6),
        Text('Free cancellation up to 1 hour before entry; after that the cancellation fee is kept. Overstay beyond the grace period is billed per extra hour.', style: T.small()),
      ]),
    );

    final peak = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Peak-hour pricing', style: T.h3()),
          subtitle: Text('Multiplies the hourly rate for bookings that start in the peak window.', style: T.small()),
          value: _peak,
          activeColor: C.secondary,
          onChanged: (v) => setState(() => _peak = v),
        ),
        if (_peak) ...[
          const SizedBox(height: 8),
          ResponsiveGrid(minWidth: 200, children: [
            _num('peakStart', 'Peak starts (hour, 0-23)', r.peakStart, suffix: ':00'),
            _num('peakEnd', 'Peak ends (hour, 0-23)', r.peakEnd, suffix: ':00'),
            _num('peakMult', 'Multiplier', r.peakMultiplier, suffix: '×', min: 1),
          ]),
        ] else ...[
          // keep controllers alive so values are available when saving
          Offstage(child: Column(children: [_num('peakStart', '', r.peakStart), _num('peakEnd', '', r.peakEnd), _num('peakMult', '', r.peakMultiplier)])),
        ],
      ]),
    );

    return Form(
      key: _form,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        vehicles,
        const SizedBox(height: 16),
        rules,
        const SizedBox(height: 16),
        peak,
        const SizedBox(height: 20),
        Align(alignment: Alignment.centerRight, child: AppButton('Save pricing', icon: Icons.save_outlined, expand: false, loading: _busy, onPressed: _save)),
      ]),
    );
  }
}
