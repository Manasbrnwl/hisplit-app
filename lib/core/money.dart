import 'package:intl/intl.dart';

/// All money is stored in paise (int) to avoid floating-point drift.
typedef Paise = int;

final _inr = NumberFormat.decimalPattern('en_IN');

/// ₹2,400 / ₹1,20,000 (Indian grouping). Whole rupees unless paise are present.
String formatInr(Paise paise, {bool signed = false}) {
  final rupees = paise.abs() / 100;
  final body = rupees == rupees.roundToDouble()
      ? _inr.format(rupees.round())
      : NumberFormat('#,##,##0.00', 'en_IN').format(rupees);
  if (!signed) return '₹$body';
  return paise < 0 ? '−₹$body' : '+₹$body';
}

Paise rupees(num r) => (r * 100).round();

/// Drops the paise from a figure the user may spend.
///
/// A derived rate — "safe to spend today", "₹73.33 a day" — is not an exact
/// amount of anything, and paise on it are noise on a number read at a
/// glance. Rounding **down** so the app never overstates what is spendable.
Paise floorToRupee(Paise p) => p >= 0 ? (p ~/ 100) * 100 : -((-p + 99) ~/ 100) * 100;

/// Drops the paise from a measured average, to the nearest rupee.
Paise roundToRupee(Paise p) => (p / 100).round() * 100;
