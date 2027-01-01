/// Builds a standard UPI payment link:  upi://pay?pa=<UPI ID>&pn=<name>&am=<amount>&cu=INR
/// Scanning a QR that holds this link opens the payer's UPI app with the details filled in.
/// Generating it proves nothing about payment: the receiver must confirm the credit.
String buildUpiUri({required String upiId, required String payeeName, required num amount}) {
  return 'upi://pay?pa=${Uri.encodeComponent(upiId.trim())}'
      '&pn=${Uri.encodeComponent(payeeName.trim())}'
      '&am=${amount.toStringAsFixed(2)}'
      '&cu=INR';
}

final _upiRe = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{1,255}@[a-zA-Z][a-zA-Z0-9]{1,63}$');

String? vUpiId(String? v, {bool required = false}) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return required ? 'Enter a UPI ID' : null;
  return _upiRe.hasMatch(t) ? null : 'Use the format name@bank';
}
