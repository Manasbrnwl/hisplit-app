import 'package:flutter/material.dart';

/// Spending categories. Ids are stored in the database; labels and colours
/// are presentation only.
enum SpendCategory {
  food('Food & dining', 'FD', Color(0xFFFFE9DC), Color(0xFFB8430F)),
  groceries('Groceries', 'GR', Color(0xFFE2F5DA), Color(0xFF2F7A1F)),
  shopping('Shopping', 'SH', Color(0xFFEDE7FF), Color(0xFF5B3CC4)),
  travel('Travel', 'TR', Color(0xFFDEE8FF), Color(0xFF2448B8)),
  bills('Bills & recharge', 'BL', Color(0xFFDDF3F0), Color(0xFF17716A)),
  entertainment('Entertainment', 'EN', Color(0xFFFFE4EE), Color(0xFFB0285F)),
  health('Health', 'HE', Color(0xFFFFE8E8), Color(0xFFB3261E)),
  people('People', 'PP', Color(0xFFE8E8F7), Color(0xFF3D3D99)),
  other('Other', 'OT', Color(0xFFEFEFF2), Color(0xFF55555F));

  const SpendCategory(this.label, this.mark, this.tint, this.ink);

  final String label;
  final String mark;
  final Color tint; // light background for the logo disc
  final Color ink; // text on that disc (≥4.5:1)

  static SpendCategory fromId(String id) => SpendCategory.values.firstWhere((c) => c.name == id, orElse: () => SpendCategory.other);
}
