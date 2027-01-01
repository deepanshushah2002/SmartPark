import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'booking_screen.dart';

IconData facilityIcon(String f) {
  final s = f.toLowerCase();
  if (s.contains('cctv')) return Icons.videocam_outlined;
  if (s.contains('secur')) return Icons.shield_outlined;
  if (s.contains('cover')) return Icons.roofing_outlined;
  if (s.contains('ev')) return Icons.ev_station_outlined;
  if (s.contains('valet')) return Icons.key_outlined;
  if (s.contains('wash')) return Icons.local_car_wash_outlined;
  return Icons.check_circle_outline;
}

Future<void> openMaps(BuildContext context, double lat, double lng, {bool directions = false}) async {
  final url = directions
      ? 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'
      : 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'Could not open maps', error: true);
}

class ParkingDetailsScreen extends ConsumerStatefulWidget {
  final ParkingLocation location;
  const ParkingDetailsScreen({super.key, required this.location});
  @override
  ConsumerState<ParkingDetailsScreen> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<ParkingDetailsScreen> {
  final _page = PageController();
  int _img = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.location;
    // Live counts (falls back to the numbers from the map until loaded).
    final slots = ref.watch(liveSlotsProvider(p.id)).valueOrNull;
    final counts = slots == null ? null : SlotCounts.from(slots);
    final total = counts?.total ?? p.total;
    final available = counts?.available ?? p.available;
    final occupied = counts?.occupied ?? p.occupied;
    final reserved = counts?.reserved ?? p.reserved;

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 240,
          backgroundColor: Colors.white,
          leading: Padding(
            padding: const EdgeInsets.all(8),
            child: CircleAvatar(
              backgroundColor: Colors.white,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.arrow_back, color: C.primary, size: 20),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              if (p.images.isEmpty)
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [C.primary, C.primaryContainer], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  child: const Icon(Icons.local_parking, size: 96, color: Color(0x33FFFFFF)),
                )
              else
                PageView.builder(
                  controller: _page,
                  itemCount: p.images.length,
                  onPageChanged: (i) => setState(() => _img = i),
                  itemBuilder: (_, i) => Image.network(
                    p.images[i],
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: C.surfaceMid, child: const Icon(Icons.broken_image_outlined, color: C.outline)),
                  ),
                ),
              if (p.images.length > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < p.images.length; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _img ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(color: i == _img ? Colors.white : Colors.white54, borderRadius: BorderRadius.circular(3)),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(p.name, style: T.h1())),
                const SizedBox(width: 8),
                StatusChip.of(available == 0 ? 'full' : (available <= 5 ? 'limited' : 'available')),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.place_outlined, size: 18, color: C.outline),
                const SizedBox(width: 6),
                Expanded(child: Text(p.address, style: T.body(C.onSurfaceVariant))),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.near_me_outlined, size: 18, color: C.outline),
                const SizedBox(width: 6),
                Text('${fmtKm(p.distanceKm)} from your location', style: T.body(C.onSurfaceVariant)),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                _stat('Capacity', '$total', C.primary),
                _stat('Available', '$available', C.successDot),
                _stat('Occupied', '$occupied', C.errorDot),
                _stat('Reserved', '$reserved', C.warningDot),
              ]),
              const SizedBox(height: 18),
              AppCard(
                child: Column(children: [
                  KeyValue('Operating hours', p.hoursLabel, bold: true),
                  const Divider(height: 8),
                  KeyValue('Vehicles supported', p.vehicleTypesLabel, bold: true),
                  const Divider(height: 8),
                  if (p.supportsTwo && p.twoHourly > 0) KeyValue('Two wheeler', '${inr(p.twoHourly)} / hour', bold: true),
                  if (p.supportsFour && p.fourHourly > 0) KeyValue('Four wheeler', '${inr(p.fourHourly)} / hour', bold: true),
                  const Divider(height: 8),
                  KeyValue('Pay at parking', p.allowCash ? 'Cash accepted' : 'Online only', bold: true),
                ]),
              ),
              if (p.facilities.isNotEmpty) ...[
                const SectionTitle('Facilities'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final f in p.facilities)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: C.outlineVariant)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(facilityIcon(f), size: 16, color: C.secondary),
                        const SizedBox(width: 6),
                        Text(f, style: T.labelSm(C.onSurface)),
                      ]),
                    ),
                ]),
              ],
              const SizedBox(height: 120),
            ]),
          ),
        ),
      ]),
      bottomSheet: Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(color: Colors.white, boxShadow: kShadowDeep),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: AppButton('map', outlined: true, icon: Icons.map_outlined, onPressed: () => openMaps(context, p.lat, p.lng)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton('directions', outlined: true, icon: Icons.directions, onPressed: () => openMaps(context, p.lat, p.lng, directions: true)),
            ),
          ]),
          const SizedBox(height: 10),
          AppButton(
            available == 0 ? 'Currently full – check other times' : 'Book parking',
            icon: Icons.confirmation_number_outlined,
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookingScreen(location: p))),
          ),
        ]),
      ),
    );
  }

  Widget _stat(String l, String v, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.outlineVariant.withValues(alpha: 0.6))),
          child: Column(children: [
            Text(v, style: T.h2(c)),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, child: Text(l, maxLines: 1, style: T.small())),
          ]),
        ),
      );
}
