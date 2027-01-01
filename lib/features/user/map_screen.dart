import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/env.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'booking_screen.dart';
import 'parking_details_screen.dart';

Color markerColor(ParkingLocation p) {
  switch (p.status) {
    case 'available':
      return C.successDot;
    case 'limited':
      return C.warningDot;
    default:
      return C.errorDot;
  }
}

class _Filters {
  double radiusKm = 10;
  String vehicle = 'any'; // any | two_wheeler | four_wheeler
  Set<String> facilities = {};
  double? maxPrice;
  bool onlyAvailable = false;

  int get activeCount =>
      (vehicle != 'any' ? 1 : 0) + facilities.length + (maxPrice != null ? 1 : 0) + (onlyAvailable ? 1 : 0);
}

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});
  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _map = MapController();
  final _filters = _Filters();
  ParkingLocation? _selected;
  final _search = TextEditingController();

  LatLng? _me;
  bool _gps = false;
  String? _gpsNote;
  List<ParkingLocation> _all = [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final p = await _locate();
    if (!mounted) return;
    setState(() => _me = p);
    await _load();
  }

  Future<LatLng> _locate() async {
    const fallback = LatLng(Env.defaultLat, Env.defaultLng);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _gpsNote = 'Location is turned off. Showing Connaught Place, New Delhi.';
        return fallback;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _gpsNote = 'Location permission denied. Showing Connaught Place, New Delhi.';
        return fallback;
      }
      // last known position is instant; only wait for a fresh GPS fix if there is none
      Position? pos;
      try {
        pos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 6)),
      );
      _gps = true;
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      _gpsNote = 'Could not get your location. Showing Connaught Place, New Delhi.';
      return fallback;
    }
  }

  Future<void> _load({bool silent = false}) async {
    final me = _me;
    if (me == null) return;
    if (!silent) setState(() => _loading = true);
    try {
      final r = await ref.read(repoProvider).nearby(me.latitude, me.longitude, _filters.radiusKm);
      if (!mounted) return;
      setState(() {
        _all = r;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _clearFilters() {
    setState(() {
      _filters.vehicle = 'any';
      _filters.facilities = {};
      _filters.maxPrice = null;
      _filters.onlyAvailable = false;
      _filters.radiusKm = 10;
      _search.clear();
    });
    _load();
  }

  List<ParkingLocation> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _all.where((p) {
      if (q.isNotEmpty && !('${p.name} ${p.address}'.toLowerCase().contains(q))) return false;
      if (_filters.vehicle == 'two_wheeler' && !p.supportsTwo) return false;
      if (_filters.vehicle == 'four_wheeler' && !p.supportsFour) return false;
      if (_filters.onlyAvailable && p.available == 0) return false;
      if (_filters.maxPrice != null && p.startingPrice > _filters.maxPrice!) return false;
      for (final f in _filters.facilities) {
        if (!p.facilities.any((x) => x.toLowerCase() == f.toLowerCase())) return false;
      }
      return true;
    }).toList();
  }

  void _openDetails(ParkingLocation p) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ParkingDetailsScreen(location: p)));
  }

  ParkingLocation? _current(List<ParkingLocation> visible) {
    if (visible.isEmpty) return null;
    for (final p in visible) {
      if (p.id == _selected?.id) return p;
    }
    return visible.first;
  }

  void _openBooking(ParkingLocation p) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => BookingScreen(location: p)));
  }

  void _showCredit() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Map data', style: T.h3()),
        content: Text('© OpenStreetMap contributors', style: T.body()),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  void _toggleVehicle(String v) => setState(() => _filters.vehicle = _filters.vehicle == v ? 'any' : v);

  void _toggleFacility(String f) => setState(() {
    final set = Set<String>.from(_filters.facilities);
    set.contains(f) ? set.remove(f) : set.add(f);
    _filters.facilities = set;
  });

  Widget _chip(String label, {required bool selected, required VoidCallback onTap, IconData? icon, Color? dot}) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Material(
      color: selected ? C.primary : Colors.white,
      elevation: 1.5,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (dot != null) ...[Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)), const SizedBox(width: 8)],
            if (icon != null) ...[Icon(icon, size: 16, color: selected ? Colors.white : C.onSurfaceVariant), const SizedBox(width: 6)],
            Text(label, style: T.labelSm(selected ? Colors.white : C.onSurface)),
          ]),
        ),
      ),
    ),
  );

  Future<void> _openFilters() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _FilterSheet(filters: _filters),
    );
    if (!mounted) return;
    setState(() {});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int>>(dbTickProvider, (prev, next) {
      if (prev != null) _load(silent: true);
    });

    final me = _me;
    if (me == null) {
      return const Scaffold(body: LoadingView());
    }
    final visible = _visible;
    final sel = _current(visible);

    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(initialCenter: me, initialZoom: 13.5, minZoom: 3, maxZoom: 18),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.smartpark.app',
            ),
            MarkerLayer(markers: [
              Marker(
                point: me,
                width: 28,
                height: 28,
                child: Container(
                  decoration: BoxDecoration(
                    color: C.secondary,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: kShadowDeep,
                  ),
                ),
              ),
              for (final p in visible)
                Marker(
                  point: LatLng(p.lat, p.lng),
                  width: 140,
                  height: 40,
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _selected = p);
                      _map.move(LatLng(p.lat, p.lng), _map.camera.zoom);
                    },
                    child: _Pin(p, selected: p.id == sel?.id),
                  ),
                ),
            ]),
          ],
        ),
        // top controls
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(children: [
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: kShadowDeep),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: T.body(),
                  decoration: InputDecoration(
                    hintText: 'Search area, parking, or landmark...',
                    hintStyle: T.body(C.outline),
                    prefixIcon: const Icon(Icons.search, color: C.primary),
                    suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (_search.text.isNotEmpty)
                        IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(_search.clear)),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: _openFilters,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: C.surfaceMid, borderRadius: BorderRadius.circular(999)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.adjust, size: 14, color: C.secondary),
                              const SizedBox(width: 4),
                              Text('${_filters.radiusKm.round()} km', style: T.labelSm(C.onSurface)),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                  _chip('All (${visible.length})', selected: _filters.activeCount == 0, onTap: () => setState(() {
                    _filters.vehicle = 'any';
                    _filters.facilities = {};
                    _filters.maxPrice = null;
                    _filters.onlyAvailable = false;
                  })),
                  _chip('Available', dot: C.successDot, selected: _filters.onlyAvailable, onTap: () => setState(() => _filters.onlyAvailable = !_filters.onlyAvailable)),
                  _chip('4-Wheeler', icon: Icons.directions_car_outlined, selected: _filters.vehicle == 'four_wheeler', onTap: () => _toggleVehicle('four_wheeler')),
                  _chip('2-Wheeler', icon: Icons.two_wheeler, selected: _filters.vehicle == 'two_wheeler', onTap: () => _toggleVehicle('two_wheeler')),
                  _chip('EV', icon: Icons.ev_station_outlined, selected: _filters.facilities.contains('EV Charging'), onTap: () => _toggleFacility('EV Charging')),
                  _chip('Covered', icon: Icons.umbrella_outlined, selected: _filters.facilities.contains('Covered Parking'), onTap: () => _toggleFacility('Covered Parking')),
                  _chip('More filters', icon: Icons.tune, selected: false, onTap: _openFilters),
                ]),
              ),
              if (_loading) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 2, color: C.secondary)),
              if (_gpsNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Material(
                    color: C.warningContainer,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(children: [
                        const Icon(Icons.location_off_outlined, size: 18, color: C.warning),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_gpsNote!, style: T.small(C.warning))),
                        InkWell(onTap: () => setState(() => _gpsNote = null), child: const Icon(Icons.close, size: 16, color: C.warning)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        if (_error != null)
          Center(child: Container(margin: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: ErrorView(_error!, onRetry: _load))),
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                _legendPill(),
                const Spacer(),
                Column(children: [
                  FloatingActionButton.small(
                    heroTag: 'refresh',
                    backgroundColor: Colors.white,
                    foregroundColor: C.primary,
                    onPressed: _load,
                    child: const Icon(Icons.refresh),
                  ),
                  const SizedBox(height: 10),
                  FloatingActionButton(
                    heroTag: 'locate',
                    backgroundColor: C.primary,
                    foregroundColor: Colors.white,
                    onPressed: () => _map.move(me, 14.5),
                    child: Icon(_gps ? Icons.my_location : Icons.location_searching),
                  ),
                ]),
              ]),
            ),
            if (!_loading && _error == null && visible.isEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: kShadowDeep),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    const Icon(Icons.search_off, color: C.secondary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('No parking found', style: T.label()),
                        Text('Try a larger radius or clear your filters.', style: T.small(C.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  AppButton('Clear search and filters', outlined: true, icon: Icons.filter_alt_off_outlined, onPressed: _clearFilters),
                ]),
              )
            else if (sel != null)
              _SelectedCard(p: sel, onDetails: () => _openDetails(sel), onBook: () => _openBooking(sel)),
          ]),
        ),
      ]),
    );
  }

  Widget _legendPill() => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _legend('Open', C.successDot),
          _legend('Limited', C.warningDot),
          _legend('Full', C.errorDot),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: _showCredit,
            child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.info_outline, size: 16, color: C.onSurfaceVariant)),
          ),
        ]),
      ),
    ),
  );

  Widget _legend(String t, Color c) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 5)]),
      ),
      const SizedBox(width: 6),
      Text(t, style: T.labelSm(C.onSurface)),
    ]),
  );
}

class _Pin extends StatelessWidget {
  final ParkingLocation p;
  final bool selected;
  const _Pin(this.p, {this.selected = false});

  @override
  Widget build(BuildContext context) {
    final c = markerColor(p);
    final full = p.status == 'full';
    final price = p.startingPrice == 0 ? '' : '${inr(p.startingPrice)} • ';
    final label = full ? 'Full' : '$price${p.available} ${p.status == 'limited' ? 'left' : 'free'}';
    return Center(
      child: AnimatedScale(
        scale: selected ? 1.12 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white, width: selected ? 2.5 : 1.5),
            boxShadow: kShadowDeep,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(full ? Icons.block : Icons.local_parking, size: 14, color: Colors.white),
            const SizedBox(width: 4),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelSm(Colors.white))),
          ]),
        ),
      ),
    );
  }
}

class _SelectedCard extends StatelessWidget {
  final ParkingLocation p;
  final VoidCallback onDetails, onBook;
  const _SelectedCard({required this.p, required this.onDetails, required this.onBook});

  static IconData _facilityIcon(String f) {
    final x = f.toLowerCase();
    if (x.contains('cctv')) return Icons.videocam_outlined;
    if (x.contains('cover')) return Icons.umbrella_outlined;
    if (x.contains('ev')) return Icons.ev_station_outlined;
    if (x.contains('secur')) return Icons.shield_outlined;
    if (x.contains('valet')) return Icons.key_outlined;
    return Icons.check_circle_outline;
  }

  Widget _imageFallback() => Container(
    width: 84,
    height: 84,
    color: C.surfaceMid,
    child: const Icon(Icons.local_parking, color: C.secondary, size: 32),
  );

  @override
  Widget build(BuildContext context) {
    final c = markerColor(p);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 36, height: 4, decoration: BoxDecoration(color: C.outlineVariant, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: p.images.isNotEmpty
                ? Image.network(p.images.first, width: 84, height: 84, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _imageFallback())
                : _imageFallback(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(p.name, style: T.h3(), maxLines: 2, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                StatusChip.of(p.status),
              ]),
              const SizedBox(height: 4),
              Text('${fmtKm(p.distanceKm)} away • ${p.address}', style: T.small(C.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Text('${p.available} / ${p.total} slots free', style: T.labelSm(c))),
                Text(p.startingPrice == 0 ? '—' : '${inr(p.startingPrice)} / hr', style: T.h3()),
              ]),
            ]),
          ),
        ]),
        if (p.facilities.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 28,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final f in p.facilities)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: C.surfaceLow, borderRadius: BorderRadius.circular(8), border: Border.all(color: C.outlineVariant.withValues(alpha: 0.6))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_facilityIcon(f), size: 14, color: C.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(f, style: T.small(C.onSurface)),
                  ]),
                ),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: AppButton('View Details', outlined: true, onPressed: onDetails)),
          const SizedBox(width: 12),
          Expanded(child: AppButton('Book Parking', onPressed: p.available == 0 ? null : onBook)),
        ]),
      ]),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final _Filters filters;
  const _FilterSheet({required this.filters});
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  static const _facilityOptions = ['Covered Parking', 'EV Charging', 'CCTV', 'Security', 'Valet'];

  @override
  Widget build(BuildContext context) {
    final f = widget.filters;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Filters', style: T.h2())),
              TextButton(
                onPressed: () => setState(() {
                  f.vehicle = 'any';
                  f.facilities = {};
                  f.maxPrice = null;
                  f.onlyAvailable = false;
                  f.radiusKm = 10;
                }),
                child: const Text('Reset'),
              ),
            ]),
            const SizedBox(height: 8),
            Text('Search radius: ${f.radiusKm.round()} km', style: T.label()),
            Slider(
              value: f.radiusKm,
              min: 1,
              max: 50,
              divisions: 49,
              activeColor: C.secondary,
              onChanged: (v) => setState(() => f.radiusKm = v),
            ),
            Text('Vehicle type', style: T.label()),
            const SizedBox(height: 8),
            SegmentPicker<String>(
              options: const [
                ('any', 'Any', null),
                ('two_wheeler', 'Two wheeler', Icons.two_wheeler),
                ('four_wheeler', 'Four wheeler', Icons.directions_car),
              ],
              value: f.vehicle,
              onChanged: (v) => setState(() => f.vehicle = v),
            ),
            const SizedBox(height: 16),
            Text('Parking type & facilities', style: T.label()),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in _facilityOptions)
                FilterChip(
                  label: Text(o),
                  selected: f.facilities.contains(o),
                  selectedColor: C.secondaryContainer,
                  checkmarkColor: C.secondary,
                  onSelected: (s) => setState(() => s ? f.facilities.add(o) : f.facilities.remove(o)),
                ),
            ]),
            const SizedBox(height: 16),
            Text(f.maxPrice == null ? 'Max price: any' : 'Max starting price: ${inr(f.maxPrice!)}/hr', style: T.label()),
            Slider(
              value: f.maxPrice ?? 200,
              min: 10,
              max: 200,
              divisions: 19,
              activeColor: C.secondary,
              label: inr(f.maxPrice ?? 200),
              onChanged: (v) => setState(() => f.maxPrice = v >= 200 ? null : v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Only show locations with free slots', style: T.body()),
              value: f.onlyAvailable,
              activeThumbColor: C.secondary,
              onChanged: (v) => setState(() => f.onlyAvailable = v),
            ),
            const SizedBox(height: 8),
            AppButton('Apply filters', onPressed: () => Navigator.pop(context)),
          ]),
        ),
      ),
    );
  }
}
