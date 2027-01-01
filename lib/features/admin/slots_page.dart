import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class SlotsPage extends ConsumerStatefulWidget {
  final AdminProfile profile;
  const SlotsPage({super.key, required this.profile});
  @override
  ConsumerState<SlotsPage> createState() => _SlotsPageState();
}

class _SlotsPageState extends ConsumerState<SlotsPage> {
  String _status = 'all';
  String _vehicle = 'all';

  bool get _canEdit => !widget.profile.isStaff;

  @override
  Widget build(BuildContext context) {
    // "All locations" in the top bar: show every parking, like the Overview numbers do.
    final scope = ref.watch(scopeLocationProvider);
    final locs = ref.watch(adminLocationsProvider).valueOrNull ?? const <ParkingLocation>[];
    if (scope == null && locs.length > 1) return _allLocations(locs);
    return LocationScope(builder: (context, locId, loc, picker) {
      final async = ref.watch(liveSlotsProvider(locId));
      return AdminPage(
        title: 'Live parking slots',
        subtitle: 'Every slot at ${loc.name}. Updates automatically.',
        actions: [
          picker,
          if (_canEdit) AppButton('Add slots', icon: Icons.add, expand: false, onPressed: () => _addSlots(locId)),
        ],
        child: AsyncBody<List<SlotState>>(
          value: async,
          onRetry: () => ref.invalidate(liveSlotsProvider(locId)),
          builder: (all) {
            final counts = SlotCounts.from(all);
            final shown = all.where((s) {
              if (_status != 'all' && s.state != _status) return false;
              if (_vehicle != 'all' && s.vehicleType != _vehicle) return false;
              return true;
            }).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ResponsiveGrid(minWidth: 200, children: [
                StatCard(label: 'Total', value: '${counts.total}', icon: Icons.local_parking, color: C.primary),
                StatCard(label: 'Available', value: '${counts.available}', icon: Icons.check_circle_outline, color: C.successDot),
                StatCard(label: 'Occupied', value: '${counts.occupied}', icon: Icons.directions_car_outlined, color: C.errorDot),
                StatCard(label: 'Reserved', value: '${counts.reserved}', icon: Icons.bookmark_outline, color: C.warningDot),
                StatCard(label: 'Maintenance', value: '${counts.maintenance}', icon: Icons.build_outlined, color: C.grey),
              ]),
              const SizedBox(height: 18),
              Wrap(spacing: 24, runSpacing: 10, children: [
                ChipFilter<String>(
                  options: const [('all', 'All'), ('available', 'Available'), ('reserved', 'Reserved'), ('occupied', 'Occupied'), ('maintenance', 'Maintenance')],
                  value: _status,
                  onChanged: (v) => setState(() => _status = v),
                ),
                ChipFilter<String>(
                  options: const [('all', 'All vehicles'), ('two_wheeler', 'Two wheeler'), ('four_wheeler', 'Four wheeler')],
                  value: _vehicle,
                  onChanged: (v) => setState(() => _vehicle = v),
                ),
              ]),
              const SizedBox(height: 16),
              if (all.isEmpty)
                const EmptyState(icon: Icons.grid_view, title: 'No slots yet', message: 'Add slots to start taking bookings at this location.')
              else if (shown.isEmpty)
                const EmptyState(icon: Icons.filter_alt_off_outlined, title: 'No slots match these filters')
              else
                ResponsiveGrid(minWidth: 180, gap: 12, children: [for (final s in shown) _SlotCard(slot: s, onTap: () => _open(s, locId))]),
            ]);
          },
        ),
      );
    });
  }

  Widget _filters() => Wrap(spacing: 24, runSpacing: 10, children: [
        ChipFilter<String>(
          options: const [('all', 'All'), ('available', 'Available'), ('reserved', 'Reserved'), ('occupied', 'Occupied'), ('maintenance', 'Maintenance')],
          value: _status,
          onChanged: (v) => setState(() => _status = v),
        ),
        ChipFilter<String>(
          options: const [('all', 'All vehicles'), ('two_wheeler', 'Two wheeler'), ('four_wheeler', 'Four wheeler')],
          value: _vehicle,
          onChanged: (v) => setState(() => _vehicle = v),
        ),
      ]);

  Widget _allLocations(List<ParkingLocation> locs) {
    return AdminPage(
      title: 'Live parking slots',
      subtitle: 'All parkings together. Choose one parking in the top bar to add or edit its slots.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _filters(),
        const SizedBox(height: 16),
        for (final l in locs) ...[
          Consumer(builder: (context, ref, _) {
            final async = ref.watch(liveSlotsProvider(l.id));
            return AsyncBody<List<SlotState>>(
              value: async,
              onRetry: () => ref.invalidate(liveSlotsProvider(l.id)),
              builder: (all) {
                final c = SlotCounts.from(all);
                final shown = all.where((x) {
                  if (_status != 'all' && x.state != _status) return false;
                  if (_vehicle != 'all' && x.vehicleType != _vehicle) return false;
                  return true;
                }).toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(l.name, style: T.h3()),
                    StatusChip('${c.available} free', tone: Tone.success),
                    StatusChip('${c.occupied} occupied', tone: Tone.error),
                    StatusChip('${c.reserved} reserved', tone: Tone.warning),
                  ]),
                  const SizedBox(height: 10),
                  if (shown.isEmpty)
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('No slots match these filters here.', style: T.small()))
                  else
                    ResponsiveGrid(minWidth: 180, gap: 12, children: [for (final x in shown) _SlotCard(slot: x, onTap: () => _open(x, l.id))]),
                  const SizedBox(height: 24),
                ]);
              },
            );
          }),
        ],
      ]),
    );
  }

  // ------------------------------------------------------------ actions
  Future<void> _open(SlotState s, String locId) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _SlotDialog(slot: s, canEdit: _canEdit, onChanged: () => ref.invalidate(liveSlotsProvider(locId))),
    );
  }

  Future<void> _addSlots(String locId) async {
    final created = await showDialog<bool>(context: context, builder: (_) => _AddSlotsDialog(locationId: locId));
    if (created == true) ref.invalidate(liveSlotsProvider(locId));
  }
}

class _SlotCard extends StatelessWidget {
  final SlotState slot;
  final VoidCallback onTap;
  const _SlotCard({required this.slot, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = slot;
    final tone = paletteOf(toneForStatus(s.state));
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor: tone.dot.withValues(alpha: 0.6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(s.code, style: T.monoLg()),
          const Spacer(),
          Icon(s.vehicleType == 'two_wheeler' ? Icons.two_wheeler : Icons.directions_car, size: 20, color: C.onSurfaceVariant),
        ]),
        const SizedBox(height: 8),
        StatusChip.of(s.state),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (s.vehicleNumber != null) Text(s.vehicleNumber!, style: T.mono(), overflow: TextOverflow.ellipsis),
            if (s.checkedInAt != null)
              Text('In ${fmtTime(s.checkedInAt!)}', style: T.small())
            else if (s.bookingCode != null)
              Text(s.bookingCode!, style: T.small(), overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}

class _SlotDialog extends ConsumerStatefulWidget {
  final SlotState slot;
  final bool canEdit;
  final VoidCallback onChanged;
  const _SlotDialog({required this.slot, required this.canEdit, required this.onChanged});
  @override
  ConsumerState<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends ConsumerState<_SlotDialog> {
  Booking? _booking;
  bool _loadingBooking = false, _busy = false;

  SlotState get s => widget.slot;

  Future<void> _showBooking() async {
    if (s.bookingId == null) return;
    setState(() => _loadingBooking = true);
    try {
      final b = await ref.read(repoProvider).bookingById(s.bookingId!);
      if (mounted) setState(() => _booking = b);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _loadingBooking = false);
    }
  }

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

  Future<void> _edit() async {
    final code = TextEditingController(text: s.code);
    String type = s.vehicleType;
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text('Edit slot', style: T.h3()),
          content: Form(
            key: key,
            child: SizedBox(
              width: 360,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AppField(controller: code, label: 'Slot ID', capitalization: TextCapitalization.characters, validator: (v) => vRequired(v, 'Slot ID')),
                const SizedBox(height: 14),
                SegmentPicker<String>(
                  options: const [('two_wheeler', 'Two wheeler', Icons.two_wheeler), ('four_wheeler', 'Four wheeler', Icons.directions_car)],
                  value: type,
                  onChanged: (v) => setS(() => type = v),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final newCode = code.text.trim().toUpperCase();
    code.dispose();
    if (ok != true) return;
    await _run(() => ref.read(repoProvider).updateSlot(s.id, {'code': newCode, 'vehicle_type': type}), 'Slot updated');
  }

  @override
  Widget build(BuildContext context) {
    final busyState = s.state == 'occupied' || s.state == 'reserved';
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('Slot ${s.code}', style: T.h2()),
              const SizedBox(width: 10),
              StatusChip.of(s.state),
              const Spacer(),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
            KeyValue('Vehicle type', vehicleLabel(s.vehicleType)),
            if (s.vehicleNumber != null) KeyValue('Vehicle number', s.vehicleNumber!, mono: true),
            if (s.bookingCode != null) KeyValue('Booking ID', s.bookingCode!, mono: true),
            if (s.checkedInAt != null) KeyValue('Check-in time', fmtDT(s.checkedInAt!)),
            if (s.bookingId != null) ...[
              const SizedBox(height: 8),
              if (_booking == null)
                AppButton('View booking information', outlined: true, loading: _loadingBooking, onPressed: _showBooking)
              else ...[
                const Divider(),
                BookingInfo(_booking!),
              ],
            ],
            if (widget.canEdit) ...[
              const Divider(height: 28),
              Row(children: [
                Expanded(child: AppButton('Edit', outlined: true, icon: Icons.edit_outlined, onPressed: busyState || _busy ? null : _edit)),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    s.isDisabled ? 'Enable slot' : 'Disable slot',
                    outlined: true,
                    icon: s.isDisabled ? Icons.check_circle_outline : Icons.block,
                    loading: _busy,
                    onPressed: busyState
                        ? null
                        : () => _run(() => ref.read(repoProvider).updateSlot(s.id, {'is_disabled': !s.isDisabled}),
                            s.isDisabled ? 'Slot enabled' : 'Slot disabled for maintenance'),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              AppButton(
                'Delete slot',
                danger: true,
                outlined: true,
                icon: Icons.delete_outline,
                onPressed: busyState || _busy
                    ? null
                    : () async {
                        final ok = await confirmDialog(context, title: 'Delete slot ${s.code}?', message: 'This cannot be undone. Slots with past bookings cannot be deleted; disable them instead.', confirmLabel: 'Delete', danger: true);
                        if (ok) await _run(() => ref.read(repoProvider).deleteSlot(s.id), 'Slot deleted');
                      },
              ),
              if (busyState) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Occupied and reserved slots cannot be changed.', style: T.small())),
            ],
          ]),
        ),
      ),
    );
  }
}

class _AddSlotsDialog extends ConsumerStatefulWidget {
  final String locationId;
  const _AddSlotsDialog({required this.locationId});
  @override
  ConsumerState<_AddSlotsDialog> createState() => _AddSlotsState();
}

class _AddSlotsState extends ConsumerState<_AddSlotsDialog> {
  final _form = GlobalKey<FormState>();
  final _prefix = TextEditingController(text: 'A');
  final _from = TextEditingController(text: '1');
  final _count = TextEditingController(text: '1');
  String _type = 'four_wheeler';
  bool _busy = false;

  @override
  void dispose() {
    _prefix.dispose();
    _from.dispose();
    _count.dispose();
    super.dispose();
  }

  List<String> get _codes {
    final from = int.tryParse(_from.text) ?? 1;
    final n = int.tryParse(_count.text) ?? 1;
    return [for (var i = 0; i < n; i++) '${_prefix.text.trim().toUpperCase()}${(from + i).toString().padLeft(2, '0')}'];
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).addSlots(widget.locationId, [for (final c in _codes) {'code': c, 'type': _type}]);
      if (mounted) {
        Navigator.pop(context, true);
        toast(context, '${_codes.length} slot(s) added');
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _codes;
    return AlertDialog(
      backgroundColor: Colors.white,
      title: Text('Add parking slots', style: T.h3()),
      content: Form(
        key: _form,
        child: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentPicker<String>(
                options: const [('two_wheeler', 'Two wheeler', Icons.two_wheeler), ('four_wheeler', 'Four wheeler', Icons.directions_car)],
                value: _type,
                onChanged: (v) => setState(() => _type = v),
              ),
              const SizedBox(height: 14),
              AppField(controller: _prefix, label: 'Row letter / prefix', hint: 'A', capitalization: TextCapitalization.characters, validator: (v) => vRequired(v, 'Prefix'), onChanged: (_) => setState(() {})),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: AppField(controller: _from, label: 'Start number', keyboardType: TextInputType.number, validator: (v) => vNumber(v, min: 1), onChanged: (_) => setState(() {}))),
                const SizedBox(width: 10),
                Expanded(child: AppField(controller: _count, label: 'How many', keyboardType: TextInputType.number, validator: (v) => vNumber(v, min: 1), onChanged: (_) => setState(() {}))),
              ]),
              const SizedBox(height: 12),
              Text(preview.length > 6 ? '${preview.take(3).join(', ')} … ${preview.last}  (${preview.length} slots)' : preview.join(', '), style: T.mono(C.secondary)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Adding...' : 'Add slots')),
      ],
    );
  }
}
