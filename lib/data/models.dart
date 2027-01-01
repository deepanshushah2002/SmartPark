import '../core/format.dart';

num _n(dynamic v) => v == null ? 0 : (v is num ? v : (num.tryParse(v.toString()) ?? 0));
double _d(dynamic v) => _n(v).toDouble();
int _i(dynamic v) => _n(v).toInt();
DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v.toString()).toLocal();
List<String> _sl(dynamic v) => v == null ? <String>[] : (v as List).map((e) => e.toString()).toList();

class ParkingLocation {
  final String id, name, address;
  final double lat, lng;
  final List<String> images, facilities;
  final String openTime, closeTime;
  final bool supportsTwo, supportsFour, allowCash, isActive;
  final String? upiId, upiName;
  final double distanceKm;
  final int total, available, reserved, occupied, maintenance;
  final double twoHourly, fourHourly;

  ParkingLocation({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.images = const [],
    this.facilities = const [],
    this.openTime = '00:00:00',
    this.closeTime = '23:59:00',
    this.supportsTwo = true,
    this.supportsFour = true,
    this.allowCash = true,
    this.isActive = true,
    this.upiId,
    this.upiName,
    this.distanceKm = 0,
    this.total = 0,
    this.available = 0,
    this.reserved = 0,
    this.occupied = 0,
    this.maintenance = 0,
    this.twoHourly = 0,
    this.fourHourly = 0,
  });

  factory ParkingLocation.fromJson(Map<String, dynamic> j) => ParkingLocation(
        id: j['id'] as String,
        name: j['name'] as String,
        address: (j['address'] ?? '') as String,
        lat: _d(j['lat']),
        lng: _d(j['lng']),
        images: _sl(j['images']),
        facilities: _sl(j['facilities']),
        openTime: (j['open_time'] ?? '00:00:00') as String,
        closeTime: (j['close_time'] ?? '23:59:00') as String,
        supportsTwo: (j['supports_two_wheeler'] ?? true) as bool,
        supportsFour: (j['supports_four_wheeler'] ?? true) as bool,
        allowCash: (j['allow_cash'] ?? true) as bool,
        isActive: (j['is_active'] ?? true) as bool,
        upiId: j['upi_id'] as String?,
        upiName: j['upi_name'] as String?,
        distanceKm: _d(j['distance_km']),
        total: _i(j['total_slots']),
        available: _i(j['available_slots']),
        reserved: _i(j['reserved_slots']),
        occupied: _i(j['occupied_slots']),
        maintenance: _i(j['maintenance_slots']),
        twoHourly: _d(j['two_hourly']),
        fourHourly: _d(j['four_hourly']),
      );

  /// available | limited | full
  String get status {
    if (total == 0 || available == 0) return 'full';
    if (available <= 5 || available / total <= 0.2) return 'limited';
    return 'available';
  }

  double get startingPrice {
    final p = <double>[if (supportsTwo && twoHourly > 0) twoHourly, if (supportsFour && fourHourly > 0) fourHourly];
    if (p.isEmpty) return 0;
    p.sort();
    return p.first;
  }

  bool get is24h => openTime.startsWith('00:00') && closeTime.startsWith('23:59');
  String get hoursLabel => is24h ? 'Open 24 hours' : '${fmtClock(openTime)} – ${fmtClock(closeTime)}';

  bool get upiEnabled => (upiId ?? '').trim().isNotEmpty;

  String get vehicleTypesLabel => [if (supportsTwo) 'Two wheeler', if (supportsFour) 'Four wheeler'].join(', ');
}

class SlotState {
  final String id, code, vehicleType, state;
  final bool isDisabled;
  final String? bookingId, bookingCode, vehicleNumber;
  final DateTime? checkedInAt;

  SlotState({
    required this.id,
    required this.code,
    required this.vehicleType,
    required this.state,
    required this.isDisabled,
    this.bookingId,
    this.bookingCode,
    this.vehicleNumber,
    this.checkedInAt,
  });

  factory SlotState.fromJson(Map<String, dynamic> j) => SlotState(
        id: j['slot_id'] as String,
        code: j['code'] as String,
        vehicleType: j['vehicle_type'] as String,
        state: j['state'] as String,
        isDisabled: (j['is_disabled'] ?? false) as bool,
        bookingId: j['booking_id'] as String?,
        bookingCode: j['booking_code'] as String?,
        vehicleNumber: j['vehicle_number'] as String?,
        checkedInAt: _dt(j['checked_in_at']),
      );
}

class SlotCounts {
  final int total, available, reserved, occupied, maintenance;
  SlotCounts(this.total, this.available, this.reserved, this.occupied, this.maintenance);

  factory SlotCounts.from(List<SlotState> s) => SlotCounts(
        s.length,
        s.where((e) => e.state == 'available').length,
        s.where((e) => e.state == 'reserved').length,
        s.where((e) => e.state == 'occupied').length,
        s.where((e) => e.state == 'maintenance').length,
      );
}

class PriceQuote {
  final int hours;
  final double rate, base, taxPercent, tax, total, peakMultiplier;
  final bool peak;
  PriceQuote.fromJson(Map<String, dynamic> j)
      : hours = _i(j['hours']),
        rate = _d(j['rate_hourly']),
        base = _d(j['base_amount']),
        taxPercent = _d(j['tax_percent']),
        tax = _d(j['tax_amount']),
        total = _d(j['total_amount']),
        peak = (j['peak_applied'] ?? false) as bool,
        peakMultiplier = _d(j['peak_multiplier']);
}

class PricingRule {
  String locationId;
  double twoHourly, twoDaily, twoExtra, fourHourly, fourDaily, fourExtra;
  int minHours, maxHours, graceMinutes, peakStart, peakEnd;
  double cancellationFee, taxPercent, peakMultiplier;
  bool peakEnabled;

  PricingRule({
    required this.locationId,
    this.twoHourly = 20,
    this.twoDaily = 120,
    this.twoExtra = 30,
    this.fourHourly = 40,
    this.fourDaily = 240,
    this.fourExtra = 60,
    this.minHours = 1,
    this.maxHours = 72,
    this.graceMinutes = 15,
    this.cancellationFee = 10,
    this.taxPercent = 5,
    this.peakEnabled = false,
    this.peakStart = 9,
    this.peakEnd = 20,
    this.peakMultiplier = 1.25,
  });

  factory PricingRule.fromJson(Map<String, dynamic> j) => PricingRule(
        locationId: j['location_id'] as String,
        twoHourly: _d(j['two_hourly']),
        twoDaily: _d(j['two_daily']),
        twoExtra: _d(j['two_extra_hour']),
        fourHourly: _d(j['four_hourly']),
        fourDaily: _d(j['four_daily']),
        fourExtra: _d(j['four_extra_hour']),
        minHours: _i(j['min_hours']),
        maxHours: _i(j['max_hours']),
        graceMinutes: _i(j['grace_minutes']),
        cancellationFee: _d(j['cancellation_fee']),
        taxPercent: _d(j['tax_percent']),
        peakEnabled: (j['peak_enabled'] ?? false) as bool,
        peakStart: _i(j['peak_start']),
        peakEnd: _i(j['peak_end']),
        peakMultiplier: _d(j['peak_multiplier']),
      );

  Map<String, dynamic> toJson() => {
        'two_hourly': twoHourly,
        'two_daily': twoDaily,
        'two_extra_hour': twoExtra,
        'four_hourly': fourHourly,
        'four_daily': fourDaily,
        'four_extra_hour': fourExtra,
        'min_hours': minHours,
        'max_hours': maxHours,
        'grace_minutes': graceMinutes,
        'cancellation_fee': cancellationFee,
        'tax_percent': taxPercent,
        'peak_enabled': peakEnabled,
        'peak_start': peakStart,
        'peak_end': peakEnd,
        'peak_multiplier': peakMultiplier,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

class Booking {
  final String id, code, qrToken, locationId, slotId;
  final String? userId;
  final String customerName, customerMobile, vehicleNumber, vehicleType;
  final String? customerEmail, vehicleModel, vehicleColor;
  final String bookingType, paymentMethod, paymentStatus, status;
  final DateTime startTime, endTime, createdAt;
  final DateTime? checkedInAt, checkedOutAt, cancelledAt;
  final double baseAmount, taxAmount, totalAmount, finalAmount, extraCharge;
  final double? cancelFee;
  final int? actualMinutes;
  final String locationName, locationAddress, slotCode;
  final double? locationLat, locationLng;
  final String? locationUpiId, locationUpiName;

  Booking({
    required this.id,
    required this.code,
    required this.qrToken,
    required this.locationId,
    required this.slotId,
    this.userId,
    required this.customerName,
    required this.customerMobile,
    required this.vehicleNumber,
    required this.vehicleType,
    this.customerEmail,
    this.vehicleModel,
    this.vehicleColor,
    required this.bookingType,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.status,
    required this.startTime,
    required this.endTime,
    required this.createdAt,
    this.checkedInAt,
    this.checkedOutAt,
    this.cancelledAt,
    required this.baseAmount,
    required this.taxAmount,
    required this.totalAmount,
    required this.finalAmount,
    required this.extraCharge,
    this.cancelFee,
    this.actualMinutes,
    required this.locationName,
    required this.locationAddress,
    required this.slotCode,
    this.locationLat,
    this.locationLng,
    this.locationUpiId,
    this.locationUpiName,
  });

  factory Booking.fromJson(Map<String, dynamic> j) {
    final loc = (j['parking_locations'] as Map?)?.cast<String, dynamic>() ?? const {};
    final slot = (j['parking_slots'] as Map?)?.cast<String, dynamic>() ?? const {};
    return Booking(
      id: j['id'] as String,
      code: j['booking_code'] as String,
      qrToken: j['qr_token'] as String,
      locationId: j['location_id'] as String,
      slotId: j['slot_id'] as String,
      userId: j['user_id'] as String?,
      customerName: j['customer_name'] as String,
      customerMobile: j['customer_mobile'] as String,
      customerEmail: j['customer_email'] as String?,
      vehicleNumber: j['vehicle_number'] as String,
      vehicleType: j['vehicle_type'] as String,
      vehicleModel: j['vehicle_model'] as String?,
      vehicleColor: j['vehicle_color'] as String?,
      bookingType: j['booking_type'] as String,
      paymentMethod: (j['payment_method'] ?? 'upi') as String,
      paymentStatus: j['payment_status'] as String,
      status: j['status'] as String,
      startTime: _dt(j['start_time'])!,
      endTime: _dt(j['end_time'])!,
      createdAt: _dt(j['created_at'])!,
      checkedInAt: _dt(j['checked_in_at']),
      checkedOutAt: _dt(j['checked_out_at']),
      cancelledAt: _dt(j['cancelled_at']),
      baseAmount: _d(j['base_amount']),
      taxAmount: _d(j['tax_amount']),
      totalAmount: _d(j['total_amount']),
      finalAmount: _d(j['final_amount']),
      extraCharge: _d(j['extra_charge']),
      cancelFee: j['cancel_fee'] == null ? null : _d(j['cancel_fee']),
      actualMinutes: j['actual_minutes'] == null ? null : _i(j['actual_minutes']),
      locationName: (loc['name'] ?? '') as String,
      locationAddress: (loc['address'] ?? '') as String,
      locationLat: loc['lat'] == null ? null : _d(loc['lat']),
      locationLng: loc['lng'] == null ? null : _d(loc['lng']),
      locationUpiId: loc['upi_id'] as String?,
      locationUpiName: loc['upi_name'] as String?,
      slotCode: (slot['code'] ?? '') as String,
    );
  }

  /// The value encoded in the QR ticket. The token is unguessable, so a QR cannot be forged.
  String get qrData => 'SP:$code:$qrToken';

  /// confirmed bookings that ran past their end time are shown as expired.
  String get displayStatus =>
      (status == 'confirmed' && endTime.isBefore(DateTime.now())) ? 'expired' : status;

  bool get isUpcoming => status == 'confirmed' && endTime.isAfter(DateTime.now());
  bool get isActive => status == 'checked_in';
  bool get canCancel => isUpcoming;
  double get hours => endTime.difference(startTime).inMinutes / 60.0;
  bool get isOnline => bookingType == 'online';

  /// A UPI booking whose money has not been confirmed by staff yet.
  bool get awaitingUpi =>
      paymentMethod == 'upi' && paymentStatus == 'pending' && (status == 'confirmed' || status == 'checked_in') &&
      (locationUpiId ?? '').isNotEmpty;
}

class AppNotification {
  final String id, title, body, type;
  final bool isRead;
  final DateTime createdAt;
  AppNotification.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        title = j['title'] as String,
        body = j['body'] as String,
        type = (j['type'] ?? 'info') as String,
        isRead = (j['is_read'] ?? false) as bool,
        createdAt = _dt(j['created_at'])!;
}

class CustomerRow {
  final String customerId, name, mobile;
  final String? email;
  final int totalBookings;
  final double totalHours, totalSpent;
  final DateTime? lastBooking;
  CustomerRow.fromJson(Map<String, dynamic> j)
      : customerId = j['customer_id'] as String,
        name = j['customer_name'] as String,
        mobile = j['mobile'] as String,
        email = j['email'] as String?,
        totalBookings = _i(j['total_bookings']),
        totalHours = _d(j['total_hours']),
        totalSpent = _d(j['total_spent']),
        lastBooking = _dt(j['last_booking']);
}

class AdminProfile {
  final String id, name, email, role;
  final String? locationId;
  AdminProfile.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['full_name'] as String,
        email = j['email'] as String,
        role = j['role'] as String,
        locationId = j['location_id'] as String?;

  bool get isSuper => role == 'super_admin';
  bool get isStaff => role == 'staff';
  String get roleLabel => switch (role) {
        'super_admin' => 'Super Admin',
        'manager' => 'Parking Manager',
        _ => 'Staff',
      };
}

class AdminStats {
  final int totalSlots, available, reserved, occupied, maintenance, bookingsToday, activeVehicles;
  final double revenueToday, revenueMonth;
  AdminStats.fromJson(Map<String, dynamic> j)
      : totalSlots = _i(j['total_slots']),
        available = _i(j['available']),
        reserved = _i(j['reserved']),
        occupied = _i(j['occupied']),
        maintenance = _i(j['maintenance']),
        bookingsToday = _i(j['bookings_today']),
        activeVehicles = _i(j['active_vehicles']),
        revenueToday = _d(j['revenue_today']),
        revenueMonth = _d(j['revenue_month']);
}

class RevenueRow {
  final String bookingId, locationId, locationName, bookingType, vehicleType;
  final double revenue, hours;
  final DateTime at;
  RevenueRow.fromJson(Map<String, dynamic> j)
      : bookingId = j['booking_id'] as String,
        locationId = j['location_id'] as String,
        locationName = j['location_name'] as String,
        bookingType = j['booking_type'] as String,
        vehicleType = j['vehicle_type'] as String,
        revenue = _d(j['revenue']),
        hours = _d(j['hours']),
        at = _dt(j['revenue_at'])!;
}

class CheckoutBill {
  final String bookingId, bookingCode, paymentStatus;
  final DateTime checkedInAt, checkedOutAt;
  final int bookedMinutes, actualMinutes, extraMinutes, extraHours;
  final double extraRate, extraCharge, extraTax, bookedAmount, finalAmount, amountDue;
  CheckoutBill.fromJson(Map<String, dynamic> j)
      : bookingId = j['booking_id'] as String,
        bookingCode = j['booking_code'] as String,
        paymentStatus = j['payment_status'] as String,
        checkedInAt = _dt(j['checked_in_at'])!,
        checkedOutAt = _dt(j['checked_out_at'])!,
        bookedMinutes = _i(j['booked_minutes']),
        actualMinutes = _i(j['actual_minutes']),
        extraMinutes = _i(j['extra_minutes']),
        extraHours = _i(j['extra_hours']),
        extraRate = _d(j['extra_rate']),
        extraCharge = _d(j['extra_charge']),
        extraTax = _d(j['extra_tax']),
        bookedAmount = _d(j['booked_amount']),
        finalAmount = _d(j['final_amount']),
        amountDue = _d(j['amount_due']);
}
