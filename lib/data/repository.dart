import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/format.dart';
import 'models.dart';

/// Every call to Supabase lives here, so screens never touch the database directly.
class Repo {
  SupabaseClient get db => Supabase.instance.client;
  String? get uid => db.auth.currentUser?.id;

  static const bookingSelect = '*, parking_locations(name,address,lat,lng,upi_id,upi_name), parking_slots(code)';

  // ------------------------------------------------------------------ auth
  // Users sign in with a mobile number. Supabase Auth needs an email, so the
  // mobile number is mapped to a private address. The real email is optional
  // and kept in the profile (used for password reset).
  String _authEmail(String mobile) => '${cleanMobile(mobile)}@smartpark.app';

  Future<void> signUp({
    required String name,
    required String mobile,
    String? email,
    required String password,
  }) async {
    final res = await db.auth.signUp(
      email: _authEmail(mobile),
      password: password,
      data: {'full_name': name.trim(), 'mobile': cleanMobile(mobile), 'contact_email': (email ?? '').trim()},
    );
    if (res.session == null) {
      throw Exception('Account created, but Supabase requires email confirmation. '
          'Turn off "Confirm email" in Authentication > Providers > Email.');
    }
  }

  Future<void> signIn(String mobile, String password) =>
      db.auth.signInWithPassword(email: _authEmail(mobile), password: password);

  Future<void> adminSignIn(String email, String password) =>
      db.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => db.auth.signOut();

  Future<String?> emailForMobile(String mobile) async {
    final r = await db.rpc('email_for_mobile', params: {'p_mobile': cleanMobile(mobile)});
    return r as String?;
  }

  Future<void> sendPasswordReset(String email) => db.auth.resetPasswordForEmail(email.trim());

  // --------------------------------------------------------------- profile
  Future<Map<String, dynamic>?> myProfile() async {
    final id = uid;
    if (id == null) return null;
    return db.from('users').select().eq('id', id).maybeSingle();
  }

  Future<void> updateProfile({required String name, String? email}) async {
    await db.from('users').update({
      'full_name': name.trim(),
      'email': (email ?? '').trim().isEmpty ? null : email!.trim(),
    }).eq('id', uid!);
  }

  Future<List<Map<String, dynamic>>> myVehicles() async {
    final r = await db.from('vehicles').select().eq('user_id', uid!).order('created_at', ascending: false);
    return (r as List).cast<Map<String, dynamic>>();
  }

  Future<void> addVehicle({required String plate, required String type, String? model}) async {
    await db.from('vehicles').insert({
      'user_id': uid!,
      'reg_number': plate,
      'vehicle_type': type,
      'model': (model ?? '').trim().isEmpty ? null : model!.trim(),
    });
  }

  Future<void> deleteVehicle(String id) async {
    await db.from('vehicles').delete().eq('id', id);
  }

  Future<void> changePassword(String newPassword) async {
    await db.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<String> uploadAvatar(Uint8List bytes, String ext) async {
    final path = '${uid!}/avatar.$ext';
    await db.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(upsert: true, contentType: 'image/$ext'),
        );
    final url = '${db.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
    await db.from('users').update({'avatar_url': url}).eq('id', uid!);
    return url;
  }

  // ----------------------------------------------------------- discovery
  Future<List<ParkingLocation>> nearby(double lat, double lng, double radiusKm) async {
    final r = await db.rpc('get_nearby_locations', params: {'p_lat': lat, 'p_lng': lng, 'p_radius_km': radiusKm});
    return (r as List).map((e) => ParkingLocation.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<List<SlotState>> slotStates(String locationId, DateTime start, DateTime end) async {
    final r = await db.rpc('slot_states', params: {
      'p_location': locationId,
      'p_start': start.toUtc().toIso8601String(),
      'p_end': end.toUtc().toIso8601String(),
    });
    return (r as List).map((e) => SlotState.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PriceQuote> quote(String locationId, String vehicleType, DateTime start, DateTime end) async {
    final r = await db.rpc('calc_price', params: {
      'p_location': locationId,
      'p_vehicle_type': vehicleType,
      'p_start': start.toUtc().toIso8601String(),
      'p_end': end.toUtc().toIso8601String(),
    });
    return PriceQuote.fromJson((r as Map).cast<String, dynamic>());
  }

  // -------------------------------------------------------------- booking
  /// Creates a booking in one database transaction and returns it.
  Future<Booking> createBooking({
    required String locationId,
    String? slotId,
    required String vehicleType,
    required String vehicleNumber,
    String? model,
    String? color,
    required String name,
    required String mobile,
    String? email,
    required DateTime start,
    required DateTime end,
    required String paymentMethod,
    String bookingType = 'online',
  }) async {
    final r = await db.rpc('create_booking', params: {
      'p_location': locationId,
      'p_slot': slotId,
      'p_vehicle_type': vehicleType,
      'p_vehicle_number': normalizePlate(vehicleNumber),
      'p_model': model,
      'p_color': color,
      'p_name': name.trim(),
      'p_mobile': cleanMobile(mobile),
      'p_email': email,
      'p_start': start.toUtc().toIso8601String(),
      'p_end': end.toUtc().toIso8601String(),
      'p_payment_method': paymentMethod,
      'p_booking_type': bookingType,
    });
    final id = (r as Map)['id'] as String;
    return bookingById(id);
  }

  Future<Booking> bookingById(String id) async {
    final r = await db.from('bookings').select(bookingSelect).eq('id', id).single();
    return Booking.fromJson(r);
  }

  Future<List<Booking>> myBookings() async {
    await db.rpc('expire_stale_bookings');
    final r = await db.from('bookings').select(bookingSelect).eq('user_id', uid!).order('start_time', ascending: false);
    return r.map<Booking>((e) => Booking.fromJson(e)).toList();
  }

  Future<Map<String, dynamic>> cancelBooking(String id) async {
    final r = await db.rpc('cancel_booking', params: {'p_booking': id});
    return (r as Map).cast<String, dynamic>();
  }

  // -------------------------------------------------------- notifications
  Stream<List<AppNotification>> notificationsStream() {
    return db
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', uid!)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(AppNotification.fromJson).toList());
  }

  Future<void> generateReminders() async {
    try {
      await db.rpc('generate_reminders');
    } catch (e) {
      logError(e);
    }
  }

  Future<void> markAllRead() async {
    await db.from('notifications').update({'is_read': true}).eq('user_id', uid!).eq('is_read', false);
  }

  Future<void> markRead(String id) async {
    await db.from('notifications').update({'is_read': true}).eq('id', id);
  }

  // ------------------------------------------------------------- realtime
  /// Calls [onChange] whenever bookings / slots change at any location.
  RealtimeChannel subscribeActivity(void Function() onChange) {
    final ch = db.channel('activity-${DateTime.now().microsecondsSinceEpoch}');
    ch
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'location_activity',
          callback: (_) => onChange(),
        )
        .subscribe();
    return ch;
  }

  Future<void> unsubscribe(RealtimeChannel ch) => db.removeChannel(ch);

  // ================================================================ ADMIN
  Future<AdminProfile?> adminProfile() async {
    final id = uid;
    if (id == null) return null;
    final r = await db.from('admins').select().eq('id', id).maybeSingle();
    return r == null ? null : AdminProfile.fromJson(r);
  }

  Future<AdminStats> adminStats(String? locationId) async {
    await db.rpc('expire_stale_bookings');
    final r = await db.rpc('admin_stats', params: {'p_location': locationId});
    return AdminStats.fromJson((r as Map).cast<String, dynamic>());
  }

  Future<List<ParkingLocation>> adminLocations(AdminProfile p) async {
    // A manager or staff account only ever sees its own parking. Without an assigned parking: nothing.
    if (!p.isSuper && p.locationId == null) return [];
    var q = db.from('parking_locations').select();
    if (!p.isSuper) q = q.eq('id', p.locationId!);
    final r = await q.order('name');
    return r.map<ParkingLocation>((e) => ParkingLocation.fromJson(e)).toList();
  }

  Future<ParkingLocation> saveLocation(Map<String, dynamic> data, {String? id}) async {
    if (id == null) {
      final r = await db.from('parking_locations').insert(data).select().single();
      return ParkingLocation.fromJson(r);
    }
    final r = await db.from('parking_locations').update(data).eq('id', id).select().single();
    return ParkingLocation.fromJson(r);
  }

  Future<void> deleteLocation(String id) async {
    await db.from('parking_locations').delete().eq('id', id);
  }

  Future<void> addSlots(String locationId, List<Map<String, String>> slots) async {
    if (slots.isEmpty) return;
    await db.from('parking_slots').insert([
      for (final s in slots) {'location_id': locationId, 'code': s['code'], 'vehicle_type': s['type']},
    ]);
  }

  Future<void> updateSlot(String id, Map<String, dynamic> data) async {
    await db.from('parking_slots').update(data).eq('id', id);
  }

  Future<void> deleteSlot(String id) async {
    await db.from('parking_slots').delete().eq('id', id);
  }

  Future<PricingRule?> pricing(String locationId) async {
    final r = await db.from('pricing_rules').select().eq('location_id', locationId).maybeSingle();
    return r == null ? null : PricingRule.fromJson(r);
  }

  Future<void> savePricing(PricingRule rule) async {
    await db.from('pricing_rules').update(rule.toJson()).eq('location_id', rule.locationId);
  }

  Future<List<Booking>> adminBookings({
    String? locationId,
    DateTime? from,
    DateTime? to,
    String? bookingType,
    String? status,
    String search = '',
    int limit = 300,
  }) async {
    var q = db.from('bookings').select(bookingSelect);
    if (locationId != null) q = q.eq('location_id', locationId);
    if (from != null) q = q.gte('created_at', from.toUtc().toIso8601String());
    if (to != null) q = q.lt('created_at', to.toUtc().toIso8601String());
    if (bookingType != null) q = q.eq('booking_type', bookingType);
    if (status != null) q = q.eq('status', status);
    final s = search.trim().replaceAll(RegExp(r'[,()%*]'), '');
    if (s.isNotEmpty) {
      q = q.or('booking_code.ilike.%$s%,customer_name.ilike.%$s%,customer_mobile.ilike.%$s%,vehicle_number.ilike.%$s%');
    }
    final r = await q.order('created_at', ascending: false).limit(limit);
    return r.map<Booking>((e) => Booking.fromJson(e)).toList();
  }

  /// Finds a booking from a scanned QR (`SP:<code>:<token>`), a booking ID, or a vehicle number.
  Future<Booking?> lookupBooking(String raw, {bool onlyActive = false}) async {
    var text = raw.trim();
    if (text.isEmpty) return null;
    String? token;
    if (text.startsWith('SP:')) {
      final parts = text.split(':');
      if (parts.length >= 3) {
        text = parts[1];
        token = parts[2];
      }
    }
    final clean = text.replaceAll(RegExp(r'[,()%*]'), '');
    var q = db.from('bookings').select(bookingSelect);
    if (token != null) {
      q = q.eq('booking_code', clean).eq('qr_token', token);
    } else {
      final plate = normalizePlate(clean);
      q = q.or('booking_code.eq.${clean.toUpperCase()},vehicle_number.eq.$plate');
    }
    if (onlyActive) q = q.eq('status', 'checked_in');
    final r = await q.order('created_at', ascending: false).limit(1);
    return r.isEmpty ? null : Booking.fromJson(r.first);
  }

  Future<List<Booking>> parkedVehicles(String? locationId) async {
    var q = db.from('bookings').select(bookingSelect).eq('status', 'checked_in');
    if (locationId != null) q = q.eq('location_id', locationId);
    final r = await q.order('checked_in_at', ascending: false);
    return r.map<Booking>((e) => Booking.fromJson(e)).toList();
  }

  Future<void> confirmPayment(String bookingId, {String? reference}) async {
    await db.rpc('confirm_payment', params: {'p_booking': bookingId, 'p_reference': reference});
  }

  Future<void> checkIn(String bookingId) async {
    await db.rpc('check_in', params: {'p_booking': bookingId});
  }

  Future<CheckoutBill> checkoutBill(String bookingId) async {
    final r = await db.rpc('checkout_calc', params: {'p_booking': bookingId});
    return CheckoutBill.fromJson((r as Map).cast<String, dynamic>());
  }

  Future<CheckoutBill> checkOut(String bookingId, {String paymentMethod = 'cash'}) async {
    final r = await db.rpc('check_out', params: {'p_booking': bookingId, 'p_payment_method': paymentMethod});
    return CheckoutBill.fromJson((r as Map).cast<String, dynamic>());
  }

  Future<List<CustomerRow>> customers(String? locationId) async {
    final r = await db.rpc('admin_customers', params: {'p_location': locationId});
    return (r as List).map((e) => CustomerRow.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<List<Booking>> bookingsForMobile(String mobile) async {
    final r = await db
        .from('bookings')
        .select(bookingSelect)
        .eq('customer_mobile', mobile)
        .order('created_at', ascending: false);
    return r.map<Booking>((e) => Booking.fromJson(e)).toList();
  }

  Future<List<RevenueRow>> revenueRows(DateTime from, DateTime to, {String? locationId}) async {
    var q = db
        .from('booking_revenue')
        .select()
        .gte('revenue_at', from.toUtc().toIso8601String())
        .lt('revenue_at', to.toUtc().toIso8601String());
    if (locationId != null) q = q.eq('location_id', locationId);
    final r = await q.order('revenue_at');
    return r.map<RevenueRow>((e) => RevenueRow.fromJson(e)).toList();
  }
}
