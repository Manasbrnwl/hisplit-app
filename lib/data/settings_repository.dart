import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/money.dart';
import 'db/database.dart';

@immutable
class AlertSettings {
  const AlertSettings({
    this.dailyBudget = 120000,
    this.popupsEnabled = true,
    this.popupMinimum = 20000,
    this.nudgesEnabled = true,
  });

  final Paise dailyBudget;
  final bool popupsEnabled;
  /// Payments below this don't pop up, so a ₹20 chai never interrupts.
  final Paise popupMinimum;
  final bool nudgesEnabled;

  AlertSettings copyWith({Paise? dailyBudget, bool? popupsEnabled, Paise? popupMinimum, bool? nudgesEnabled}) => AlertSettings(
        dailyBudget: dailyBudget ?? this.dailyBudget,
        popupsEnabled: popupsEnabled ?? this.popupsEnabled,
        popupMinimum: popupMinimum ?? this.popupMinimum,
        nudgesEnabled: nudgesEnabled ?? this.nudgesEnabled,
      );

  static AlertSettings fromRows(Map<String, String> m) {
    const d = AlertSettings();
    return AlertSettings(
      dailyBudget: int.tryParse(m['daily_budget'] ?? '') ?? d.dailyBudget,
      popupsEnabled: (m['popups_enabled'] ?? '${d.popupsEnabled}') == 'true',
      popupMinimum: int.tryParse(m['popup_minimum'] ?? '') ?? d.popupMinimum,
      nudgesEnabled: (m['nudges_enabled'] ?? '${d.nudgesEnabled}') == 'true',
    );
  }

  Map<String, String> toRows() => {
        'daily_budget': '$dailyBudget',
        'popups_enabled': '$popupsEnabled',
        'popup_minimum': '$popupMinimum',
        'nudges_enabled': '$nudgesEnabled',
      };
}

class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  Stream<AlertSettings> watch() =>
      _db.select(_db.appSettings).watch().map((rows) => AlertSettings.fromRows({for (final r in rows) r.key: r.value}));

  /// One loose key, e.g. the user's own UPI ID for pay links.
  Stream<String?> watchValue(String key) => (_db.select(_db.appSettings)..where((r) => r.key.equals(key)))
      .watchSingleOrNull()
      .map((r) => (r?.value.isEmpty ?? true) ? null : r!.value);

  Future<void> setValue(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(AppSetting(key: key, value: value.trim()));

  Future<void> save(AlertSettings s) => _db.batch((b) {
        for (final e in s.toRows().entries) {
          b.insert(_db.appSettings, AppSetting(key: e.key, value: e.value), mode: InsertMode.insertOrReplace);
        }
      });
}
