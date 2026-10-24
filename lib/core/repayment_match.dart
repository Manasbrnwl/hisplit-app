import 'money.dart';

class PersonRef {
  const PersonRef({required this.id, required this.name, this.upiId});
  final int id;
  final String name;
  final String? upiId;
}

/// Finds who an incoming payment came from, so it can settle their balance
/// instead of counting as income. Returns null unless the match is
/// unambiguous and the person actually owes about that much.
///
/// 1. The sender's UPI ID equals a saved UPI ID.
/// 2. Otherwise the names agree for exactly one person: all words of one
///    name appear in the other ("Nisha" ↔ "Nisha Kapoor" either way; two
///    Nishas match nobody).
/// Either way the amount must not exceed what they owe (₹1 tolerance).
int? matchRepayment({
  required String payerName,
  required String? payerVpa,
  required Paise amount,
  required List<PersonRef> people,
  required Map<int, Paise> balances,
}) {
  bool owesEnough(int id) => (balances[id] ?? 0) > 0 && amount <= (balances[id] ?? 0) + 100;

  if (payerVpa != null) {
    final byVpa = people.where((p) => p.upiId != null && p.upiId!.toLowerCase() == payerVpa.toLowerCase()).toList();
    if (byVpa.length == 1) return owesEnough(byVpa.first.id) ? byVpa.first.id : null;
  }

  final payerWords = _words(payerName);
  if (payerWords.isEmpty) return null;
  final byName = people.where((p) {
    final w = _words(p.name);
    return w.isNotEmpty && (w.every(payerWords.contains) || payerWords.every(w.contains));
  }).toList();
  if (byName.length != 1) return null;
  return owesEnough(byName.first.id) ? byName.first.id : null;
}

Set<String> _words(String s) =>
    s.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.length >= 2).toSet();
