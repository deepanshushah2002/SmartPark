import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'repository.dart';

final repoProvider = Provider<Repo>((ref) => Repo());

/// Emits the current auth session and every later change.
final sessionProvider = StreamProvider<Session?>((ref) async* {
  final auth = Supabase.instance.client.auth;
  yield auth.currentSession;
  await for (final s in auth.onAuthStateChange) {
    yield s.session;
  }
});

/// Ticks whenever bookings or slots change anywhere. Watch it to refetch live data.
final dbTickProvider = StreamProvider.autoDispose<int>((ref) {
  final repo = ref.watch(repoProvider);
  final ctrl = StreamController<int>();
  var n = 0;
  ctrl.add(0);
  final ch = repo.subscribeActivity(() {
    if (!ctrl.isClosed) ctrl.add(++n);
  });
  ref.onDispose(() {
    repo.unsubscribe(ch);
    ctrl.close();
  });
  return ctrl.stream;
});

// ----------------------------------------------------------------- user app
final profileProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(repoProvider).myProfile();
});

final myVehiclesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(repoProvider).myVehicles();
});

final myBookingsProvider = FutureProvider.autoDispose<List<Booking>>((ref) {
  ref.watch(dbTickProvider);
  return ref.watch(repoProvider).myBookings();
});

// ---------------------------------------------------------------- admin app
final adminProfileProvider = FutureProvider.autoDispose<AdminProfile?>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(repoProvider).adminProfile();
});

/// Location chosen in the admin top bar (null = all locations the admin may see).
final selectedLocationProvider = StateProvider<String?>((ref) => null);

/// Location the admin is effectively scoped to. Managers and staff are locked to their own.
final scopeLocationProvider = Provider.autoDispose<String?>((ref) {
  final p = ref.watch(adminProfileProvider).valueOrNull;
  if (p != null && !p.isSuper && p.locationId != null) return p.locationId;
  return ref.watch(selectedLocationProvider);
});

final adminLocationsProvider = FutureProvider.autoDispose<List<ParkingLocation>>((ref) async {
  ref.watch(dbTickProvider);
  final p = await ref.watch(adminProfileProvider.future);
  if (p == null) return [];
  return ref.watch(repoProvider).adminLocations(p);
});

final adminStatsProvider = FutureProvider.autoDispose<AdminStats>((ref) {
  ref.watch(dbTickProvider);
  final loc = ref.watch(scopeLocationProvider);
  return ref.watch(repoProvider).adminStats(loc);
});

final parkedVehiclesProvider = FutureProvider.autoDispose<List<Booking>>((ref) {
  ref.watch(dbTickProvider);
  final loc = ref.watch(scopeLocationProvider);
  return ref.watch(repoProvider).parkedVehicles(loc);
});

final adminCustomersProvider = FutureProvider.autoDispose<List<CustomerRow>>((ref) {
  ref.watch(dbTickProvider);
  final loc = ref.watch(scopeLocationProvider);
  return ref.watch(repoProvider).customers(loc);
});

/// Live slot states for one location, refreshed on every change.
final liveSlotsProvider = FutureProvider.autoDispose.family<List<SlotState>, String>((ref, locationId) {
  ref.watch(dbTickProvider);
  final now = DateTime.now();
  return ref.watch(repoProvider).slotStates(locationId, now, now.add(const Duration(hours: 1)));
});

/// Admin navigation index.
final adminPageProvider = StateProvider<String>((ref) => 'overview');
