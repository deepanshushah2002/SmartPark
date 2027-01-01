import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Standard page frame: title, optional subtitle and actions, then the body.
class AdminPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;
  final bool scroll;
  const AdminPage({super.key, required this.title, this.subtitle, this.actions = const [], required this.child, this.scroll = true});

  @override
  Widget build(BuildContext context) {
    final head = Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: isWide(context) ? T.h1() : T.h2()),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: T.body(C.onSurfaceVariant))),
          ]),
        ),
        if (actions.isNotEmpty) Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
      ],
    );
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, const SizedBox(height: 20), child]);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: scroll
            ? SingleChildScrollView(padding: EdgeInsets.all(isWide(context) ? 24 : 16), child: body)
            : Padding(padding: EdgeInsets.all(isWide(context) ? 24 : 16), child: body),
      ),
    );
  }
}

/// Lays children out in equal-width columns that fit the available width.
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minWidth;
  final double gap;
  const ResponsiveGrid({super.key, required this.children, this.minWidth = 260, this.gap = 16});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = ((c.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, 12);
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

/// Resolves which single parking location a page works on.
/// Managers/staff are locked to theirs; super admins pick from a dropdown (or use the top-bar choice).
class LocationScope extends ConsumerStatefulWidget {
  final Widget Function(BuildContext context, String locationId, ParkingLocation location, Widget picker) builder;
  const LocationScope({super.key, required this.builder});
  @override
  ConsumerState<LocationScope> createState() => _LocationScopeState();
}

class _LocationScopeState extends ConsumerState<LocationScope> {
  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(scopeLocationProvider);
    final profile = ref.watch(adminProfileProvider).valueOrNull;
    final locked = profile != null && !profile.isSuper && profile.locationId != null;
    final locs = ref.watch(adminLocationsProvider);
    return AsyncBody<List<ParkingLocation>>(
      value: locs,
      onRetry: () => ref.invalidate(adminLocationsProvider),
      builder: (list) {
        if (list.isEmpty) {
          return const EmptyState(icon: Icons.local_parking, title: 'No parking locations', message: 'Add a parking location first.');
        }
        final id = list.any((l) => l.id == scope) ? scope! : list.first.id;
        final loc = list.firstWhere((l) => l.id == id, orElse: () => list.first);
        final Widget picker = locked || list.length == 1
            ? Chip(avatar: const Icon(Icons.place_outlined, size: 18), label: Text(loc.name), backgroundColor: C.surfaceLow, side: BorderSide.none)
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.outlineVariant)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: loc.id,
                    items: [for (final l in list) DropdownMenuItem(value: l.id, child: Text(l.name, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => ref.read(selectedLocationProvider.notifier).state = v,
                  ),
                ),
              );
        return widget.builder(context, loc.id, loc, picker);
      },
    );
  }
}

/// A white card that holds a table or list.
class TableCard extends StatelessWidget {
  final Widget child;
  const TableCard({super.key, required this.child});
  @override
  Widget build(BuildContext context) => AppCard(padding: EdgeInsets.zero, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: child));
}

/// Horizontal single-choice filter chips.
class ChipFilter<V> extends StatelessWidget {
  final List<(V, String)> options;
  final V value;
  final ValueChanged<V> onChanged;
  const ChipFilter({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // Plain tappable pills instead of ChoiceChip, so the selected state always follows `value`.
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        Material(
          key: ValueKey('chip-${o.$1}'),
          color: o.$1 == value ? C.primary : Colors.white,
          shape: StadiumBorder(side: BorderSide(color: o.$1 == value ? C.primary : C.outlineVariant)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => onChanged(o.$1),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (o.$1 == value) ...[const Icon(Icons.check, size: 16, color: Colors.white), const SizedBox(width: 6)],
                Text(o.$2, style: T.labelSm(o.$1 == value ? Colors.white : C.onSurface)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;
  const SearchBox({super.key, required this.controller, required this.hint, required this.onChanged, this.width = 340});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: T.body(),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: T.body(C.outline),
          prefixIcon: const Icon(Icons.search, color: C.outline),
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.outlineVariant)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.outlineVariant)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.secondary, width: 1.6)),
        ),
      ),
    );
  }
}

/// Opens the camera and returns the first QR code it reads (or null if closed).
Future<String?> scanQr(BuildContext context) => showDialog<String>(context: context, builder: (_) => const _ScanDialog());

class _ScanDialog extends StatefulWidget {
  const _ScanDialog();
  @override
  State<_ScanDialog> createState() => _ScanDialogState();
}

class _ScanDialogState extends State<_ScanDialog> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text('Scan QR ticket', style: T.h3())),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 320,
                width: double.infinity,
                child: MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    if (_done) return;
                    for (final b in capture.barcodes) {
                      final v = b.rawValue;
                      if (v != null && v.isNotEmpty) {
                        _done = true;
                        Navigator.pop(context, v);
                        return;
                      }
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text('Hold the customer\'s QR ticket inside the frame. Allow camera access if asked.', style: T.small(), textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

/// Booking summary used by check-in, check-out and booking detail dialogs.
class BookingInfo extends StatelessWidget {
  final Booking b;
  const BookingInfo(this.b, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      KeyValue('Booking ID', b.code, mono: true),
      KeyValue('Customer', b.customerName, bold: true),
      KeyValue('Mobile', b.customerMobile),
      KeyValue('Vehicle number', b.vehicleNumber, mono: true),
      KeyValue('Vehicle type', vehicleLabel(b.vehicleType)),
      KeyValue('Parking location', b.locationName),
      KeyValue('Parking slot', b.slotCode, mono: true),
      KeyValue('Booking type', b.isOnline ? 'Online' : 'Walk-in'),
      KeyValue('Booked time', '${fmtDT(b.startTime)} → ${fmtDT(b.endTime)}'),
      if (b.checkedInAt != null) KeyValue('Checked in', fmtDT(b.checkedInAt!)),
      if (b.checkedOutAt != null) KeyValue('Checked out', fmtDT(b.checkedOutAt!)),
      KeyValue('Amount', inr(b.finalAmount), bold: true),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text('Payment', style: T.body(C.onSurfaceVariant)),
          const Spacer(),
          StatusChip.of(b.paymentStatus),
          const SizedBox(width: 6),
          Text(paymentLabel(b.paymentMethod), style: T.small()),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text('Booking status', style: T.body(C.onSurfaceVariant)),
          const Spacer(),
          StatusChip.of(b.displayStatus),
        ]),
      ),
    ]);
  }
}
