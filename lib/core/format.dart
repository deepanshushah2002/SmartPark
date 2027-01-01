import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String inr(num v) {
  final hasDecimals = (v * 100).round() % 100 != 0;
  return NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: hasDecimals ? 2 : 0).format(v);
}

String fmtDate(DateTime d) => DateFormat('d MMM yyyy').format(d);
String fmtTime(DateTime d) => DateFormat('h:mm a').format(d);
String fmtDT(DateTime d) => DateFormat('d MMM, h:mm a').format(d);
String fmtDay(DateTime d) => DateFormat('EEE, d MMM').format(d);

String fmtDuration(num minutes) {
  final m = minutes.round();
  if (m < 60) return '${m}m';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

/// "06:00:00" -> "6:00 AM"
String fmtClock(String hhmmss) {
  final p = hhmmss.split(':');
  final h = int.tryParse(p[0]) ?? 0;
  final m = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
  return DateFormat('h:mm a').format(DateTime(2000, 1, 1, h, m));
}

String fmtKm(double km) => km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';

String vehicleLabel(String type) => type == 'two_wheeler' ? 'Two wheeler' : 'Four wheeler';

String paymentLabel(String m) {
  switch (m) {
    case 'upi':
      return 'UPI';
    case 'card':
      return 'Credit/Debit card';
    case 'netbanking':
      return 'Net banking';
    case 'cash':
      return 'Cash at parking';
    default:
      return m;
  }
}

String cleanMobile(String v) {
  final d = v.replaceAll(RegExp(r'\D'), '');
  return d.length > 10 ? d.substring(d.length - 10) : d;
}

String normalizePlate(String v) => v.toUpperCase().replaceAll(RegExp(r'\s+'), '');

/// Turns any thrown object into a short, readable message.
String errMsg(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  final s = e.toString();
  return s.replaceFirst('Exception: ', '');
}

// ---- validators ----
String? vRequired(String? v, [String label = 'This field']) =>
    (v == null || v.trim().isEmpty) ? '$label is required' : null;

String? vMobile(String? v) {
  final d = cleanMobile(v ?? '');
  if (d.length != 10) return 'Enter a valid 10-digit mobile number';
  return null;
}

String? vEmailOptional(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'Enter a valid email address';
}

String? vEmail(String? v) {
  if (v == null || v.trim().isEmpty) return 'Email is required';
  return vEmailOptional(v);
}

String? vPassword(String? v) => (v == null || v.length < 6) ? 'Use at least 6 characters' : null;

String? vPlate(String? v) {
  final p = normalizePlate(v ?? '');
  if (p.isEmpty) return 'Vehicle number is required';
  if (p.length < 6 || p.length > 12) return 'Enter a valid registration number';
  return null;
}

String? vNumber(String? v, {double min = 0}) {
  final n = double.tryParse((v ?? '').trim());
  if (n == null) return 'Enter a number';
  if (n < min) return 'Must be at least ${min.toString().replaceAll(RegExp(r'\.0$'), '')}';
  return null;
}

void logError(Object e, [StackTrace? st]) {
  if (kDebugMode) debugPrint('SmartPark error: $e\n${st ?? ''}');
}
