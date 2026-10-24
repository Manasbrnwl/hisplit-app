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
