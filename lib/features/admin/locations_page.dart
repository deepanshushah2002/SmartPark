import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/upi.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class LocationsPage extends ConsumerWidget {
  final AdminProfile profile;
  const LocationsPage({super.key, required this.profile});

  Future<void> _edit(BuildContext context, WidgetRef ref, ParkingLocation? loc) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _LocationDialog(location: loc));
    if (saved == true) {
      ref.invalidate(adminLocationsProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminLocationsProvider);
    return AdminPage(
      title: 'Parking locations',
      subtitle: profile.isSuper ? 'Add, edit and deactivate parking locations.' : 'Edit the location assigned to you.',
      actions: [
        if (profile.isSuper) AppButton('Add location', icon: Icons.add, expand: false, onPressed: () => _edit(context, ref, null)),
      ],
      child: AsyncBody<List<ParkingLocation>>(
        value: async,
        onRetry: () => ref.invalidate(adminLocationsProvider),
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.local_parking, title: 'No parking locations', message: 'Add your first location to start taking bookings.');
          }
          return ResponsiveGrid(minWidth: 420, children: [
            for (final l in list) _LocationCard(loc: l, isSuper: profile.isSuper, onEdit: () => _edit(context, ref, l)),
          ]);
        },
      ),
    );
  }
}

class _LocationCard extends ConsumerWidget {
  final ParkingLocation loc;
  final bool isSuper;
  final VoidCallback onEdit;
  const _LocationCard({required this.loc, required this.isSuper, required this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(liveSlotsProvider(loc.id)).valueOrNull;
    final counts = slots == null ? null : SlotCounts.from(slots);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(loc.name, style: T.h3())),
          StatusChip(loc.isActive ? 'Active' : 'Inactive', tone: loc.isActive ? Tone.success : Tone.neutral),
        ]),
        const SizedBox(height: 4),
        Text(loc.address, style: T.body(C.onSurfaceVariant)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _pill(Icons.grid_view, counts == null ? '… slots' : '${counts.total} slots'),
          _pill(Icons.schedule, loc.hoursLabel),
          _pill(Icons.directions_car_outlined, loc.vehicleTypesLabel),
          if (loc.upiEnabled) _pill(Icons.qr_code_2, loc.upiId!),
          _pill(Icons.my_location, '${loc.lat.toStringAsFixed(4)}, ${loc.lng.toStringAsFixed(4)}'),
        ]),
        const Divider(height: 24),
        Wrap(spacing: 8, runSpacing: 4, children: [
          TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
          TextButton.icon(
            onPressed: () async {
              final next = !loc.isActive;
              final ok = await confirmDialog(context,
                  title: next ? 'Activate ${loc.name}?' : 'Deactivate ${loc.name}?',
                  message: next ? 'It will appear on the map again.' : 'It disappears from the user map and cannot take new bookings. Existing bookings are kept.',
                  confirmLabel: next ? 'Activate' : 'Deactivate',
                  danger: !next);
              if (!ok) return;
              try {
                await ref.read(repoProvider).saveLocation({'is_active': next}, id: loc.id);
                ref.invalidate(adminLocationsProvider);
                if (context.mounted) toast(context, next ? 'Location activated' : 'Location deactivated');
              } catch (e) {
                if (context.mounted) toast(context, errMsg(e), error: true);
              }
            },
            icon: Icon(loc.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline, size: 18),
            label: Text(loc.isActive ? 'Deactivate' : 'Activate'),
          ),
          if (isSuper)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: C.error),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Delete ${loc.name}?',
                    message: 'This permanently deletes the location and its slots. Locations with bookings cannot be deleted. Deactivate them instead.',
                    confirmLabel: 'Delete',
                    danger: true);
                if (!ok) return;
                try {
                  await ref.read(repoProvider).deleteLocation(loc.id);
                  ref.invalidate(adminLocationsProvider);
                  if (context.mounted) toast(context, 'Location deleted');
                } catch (e) {
                  if (context.mounted) toast(context, 'Cannot delete: it has bookings. Deactivate it instead.', error: true);
                }
              },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete'),
            ),
        ]),
      ]),
    );
  }

  Widget _pill(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: C.surfaceLow, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: C.secondary),
          const SizedBox(width: 6),
          Flexible(child: Text(t, style: T.labelSm(C.onSurface), overflow: TextOverflow.ellipsis)),
        ]),
      );
}

class _LocationDialog extends ConsumerStatefulWidget {
  final ParkingLocation? location;
  const _LocationDialog({this.location});
  @override
  ConsumerState<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends ConsumerState<_LocationDialog> {
  static const _facilityOptions = ['CCTV', 'Security', 'Covered Parking', 'EV Charging', 'Valet', 'Car Wash'];

  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _address, _lat, _lng, _images, _upiId, _upiName, _four, _two;
  late TimeOfDay _open, _close;
  late bool _supportsTwo, _supportsFour, _allowCash, _active;
  late Set<String> _facilities;
  bool _busy = false;

  ParkingLocation? get loc => widget.location;
  bool get _isNew => loc == null;

  TimeOfDay _parse(String s) {
    final p = s.split(':');
    return TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

  @override
  void initState() {
    super.initState();
    final l = loc;
    _name = TextEditingController(text: l?.name ?? '');
    _address = TextEditingController(text: l?.address ?? '');
    _lat = TextEditingController(text: l == null ? '' : l.lat.toString());
    _lng = TextEditingController(text: l == null ? '' : l.lng.toString());
    _images = TextEditingController(text: l?.images.join('\n') ?? '');
    _upiId = TextEditingController(text: l?.upiId ?? '');
    _upiName = TextEditingController(text: l?.upiName ?? '');
    _four = TextEditingController(text: '20');
    _two = TextEditingController(text: '10');
    _open = _parse(l?.openTime ?? '00:00:00');
    _close = _parse(l?.closeTime ?? '23:59:00');
    _supportsTwo = l?.supportsTwo ?? true;
    _supportsFour = l?.supportsFour ?? true;
    _allowCash = l?.allowCash ?? true;
    _active = l?.isActive ?? true;
    _facilities = {...?l?.facilities};
  }

  @override
  void dispose() {
    for (final c in [_name, _address, _lat, _lng, _images, _upiId, _upiName, _four, _two]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime(bool open) async {
    final t = await showTimePicker(context: context, initialTime: open ? _open : _close);
    if (t != null) setState(() => open ? _open = t : _close = t);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!_supportsTwo && !_supportsFour) {
      toast(context, 'Choose at least one vehicle type', error: true);
      return;
    }
    final data = {
      'name': _name.text.trim(),
      'address': _address.text.trim(),
      'lat': double.parse(_lat.text.trim()),
      'lng': double.parse(_lng.text.trim()),
      'images': _images.text.split(RegExp(r'[\n,]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      'open_time': _fmt(_open),
      'close_time': _fmt(_close),
      'supports_two_wheeler': _supportsTwo,
      'supports_four_wheeler': _supportsFour,
      'facilities': _facilities.toList(),
      'allow_cash': _allowCash,
      'upi_id': _upiId.text.trim().isEmpty ? null : _upiId.text.trim(),
      'upi_name': _upiName.text.trim().isEmpty ? null : _upiName.text.trim(),
      'is_active': _active,
    };
    setState(() => _busy = true);
    try {
      final repo = ref.read(repoProvider);
      final saved = await repo.saveLocation(data, id: loc?.id);
      if (_isNew) {
        final nFour = _supportsFour ? (int.tryParse(_four.text) ?? 0) : 0;
        final nTwo = _supportsTwo ? (int.tryParse(_two.text) ?? 0) : 0;
        await repo.addSlots(saved.id, [
          for (var i = 1; i <= nFour; i++) {'code': 'A${i.toString().padLeft(2, '0')}', 'type': 'four_wheeler'},
          for (var i = 1; i <= nTwo; i++) {'code': 'B${i.toString().padLeft(2, '0')}', 'type': 'two_wheeler'},
        ]);
      }
      if (mounted) {
        Navigator.pop(context, true);
        toast(context, _isNew ? 'Location added' : 'Location updated');
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? coord(String? v, double lim) {
      final n = double.tryParse((v ?? '').trim());
      if (n == null) return 'Enter a number';
      if (n.abs() > lim) return 'Out of range';
      return null;
    }

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
            child: Row(children: [
              Expanded(child: Text(_isNew ? 'Add parking location' : 'Edit parking location', style: T.h2())),
              IconButton(onPressed: () => Navigator.pop(context, false), icon: const Icon(Icons.close)),
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Form(
                key: _form,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AppField(controller: _name, label: 'Parking name', validator: (v) => vRequired(v, 'Name'), capitalization: TextCapitalization.words),
                  const SizedBox(height: 14),
                  AppField(controller: _address, label: 'Complete address', maxLines: 2, validator: (v) => vRequired(v, 'Address')),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: AppField(controller: _lat, label: 'Latitude', hint: '28.6315', keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => coord(v, 90))),
                    const SizedBox(width: 10),
                    Expanded(child: AppField(controller: _lng, label: 'Longitude', hint: '77.2167', keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => coord(v, 180))),
                  ]),
                  const SizedBox(height: 14),
                  AppField(controller: _images, label: 'Image URLs (one per line)', hint: 'https://...', maxLines: 3),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: _timeTile('Opens', _open, () => _pickTime(true))),
                    const SizedBox(width: 10),
                    Expanded(child: _timeTile('Closes', _close, () => _pickTime(false))),
                  ]),
                  const SizedBox(height: 14),
                  Text('Supported vehicles', style: T.labelSm(C.onSurface)),
                  Wrap(spacing: 8, children: [
                    FilterChip(label: const Text('Two wheeler'), selected: _supportsTwo, onSelected: (v) => setState(() => _supportsTwo = v)),
                    FilterChip(label: const Text('Four wheeler'), selected: _supportsFour, onSelected: (v) => setState(() => _supportsFour = v)),
                  ]),
                  const SizedBox(height: 14),
                  Text('Facilities', style: T.labelSm(C.onSurface)),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final f in {..._facilityOptions, ..._facilities})
                      FilterChip(label: Text(f), selected: _facilities.contains(f), onSelected: (v) => setState(() => v ? _facilities.add(f) : _facilities.remove(f))),
                  ]),
                  if (_isNew) ...[
                    const SizedBox(height: 14),
                    Text('Initial slots (more can be added later)', style: T.labelSm(C.onSurface)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(child: AppField(controller: _four, label: 'Four-wheeler slots (A01…)', keyboardType: TextInputType.number, validator: (v) => vNumber(v))),
                      const SizedBox(width: 10),
                      Expanded(child: AppField(controller: _two, label: 'Two-wheeler slots (B01…)', keyboardType: TextInputType.number, validator: (v) => vNumber(v))),
                    ]),
                  ],
                  const Divider(height: 32),
                  Text('Payments', style: T.h3()),
                  const SizedBox(height: 10),
                  AppField(controller: _upiId, label: 'UPI ID that receives payments (optional)', hint: 'name@bank', validator: (v) => vUpiId(v)),
                  const SizedBox(height: 14),
                  AppField(controller: _upiName, label: 'Payee name shown in UPI apps', hint: 'Your business name', validator: (v) => (_upiId.text.trim().isNotEmpty && (v ?? '').trim().isEmpty) ? 'Enter the payee name' : null),
                  const SizedBox(height: 6),
                  Text('Only the UPI ID and name are stored. We never ask for a UPI PIN, OTP or bank password.', style: T.small()),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: Text('Accept cash at parking', style: T.body()), value: _allowCash, activeColor: C.secondary, onChanged: (v) => setState(() => _allowCash = v)),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: Text('Location is active', style: T.body()), subtitle: Text('Inactive locations are hidden from users.', style: T.small()), value: _active, activeColor: C.secondary, onChanged: (v) => setState(() => _active = v)),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Row(children: [
              Expanded(child: AppButton('Cancel', outlined: true, onPressed: () => Navigator.pop(context, false))),
              const SizedBox(width: 10),
              Expanded(child: AppButton(_isNew ? 'Add location' : 'Save changes', loading: _busy, onPressed: _save)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _timeTile(String label, TimeOfDay t, VoidCallback onTap) => AppCard(
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Row(children: [
          const Icon(Icons.schedule, color: C.secondary),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: T.small()), Text(t.format(context), style: T.label())]),
        ]),
      );
}
