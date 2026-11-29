import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../core/categories.dart';
import '../core/money.dart';
import '../core/sms_learning.dart';
import '../sms/sms_channel.dart';
import 'db/database.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

@immutable
class LearningStats {
  const LearningStats({required this.payments, required this.notPayments, required this.merchants, required this.examples});
  final int payments; // formats taught as payments
  final int notPayments; // formats taught as not payments
  final int merchants;
  final int examples; // labelled messages the classifier has seen
  bool get isEmpty => payments + notPayments + merchants + examples == 0;
}

/// Keeps what the user has taught (in app settings, so it travels with the
/// Drive backup) and applies each lesson to the ledger right away.
class LearningRepository {
  LearningRepository(this._db, this._settings, this._ledger);
  final AppDatabase _db;
  final SettingsRepository _settings;
  final LedgerRepository _ledger;

  static const _formatsKey = 'learn_formats';
  static const _merchantsKey = 'learn_merchants';
  static const _nbKey = 'learn_nb';

  Future<SmsLearner> load() async {
    final f = await _settings.watchValue(_formatsKey).first;
    final m = await _settings.watchValue(_merchantsKey).first;
    return SmsLearner(
      formats: f == null
          ? {}
          : {for (final e in (jsonDecode(f) as Map<String, dynamic>).entries) e.key: LearnedFormat.fromMap((e.value as Map).cast<String, dynamic>())},
      merchants: m == null ? {} : {for (final e in (jsonDecode(m) as Map<String, dynamic>).entries) e.key: SpendCategory.fromId(e.value as String)},
      nb: NaiveBayes.fromJson(await _settings.watchValue(_nbKey).first),
    );
  }

  Future<void> _save(SmsLearner l) async {
    await _settings.setValue(_formatsKey, jsonEncode({for (final e in l.formats.entries) e.key: e.value.toMap()}));
    await _settings.setValue(_merchantsKey, jsonEncode({for (final e in l.merchants.entries) e.key: e.value.name}));
    await _settings.setValue(_nbKey, l.nb.toJson());
  }

  Stream<LearningStats> watchStats() => _db.select(_db.appSettings).watch().asyncMap((_) async {
        final l = await load();
        return LearningStats(
          payments: l.formats.values.where((f) => f.isPayment).length,
          notPayments: l.formats.values.where((f) => !f.isPayment).length,
          merchants: l.merchants.length,
          examples: l.nb.examples,
        );
      });

  /// "Not a payment": forget this entry, and every stored entry in the same
  /// format. Returns how many entries were removed.
  Future<int> teachNotPayment(Txn txn) async {
    final raw = txn.rawSms, sender = txn.smsSender;
    final l = await load();
    var removed = 0;
    if (raw != null && sender != null) {
      final key = formatKey(sender, raw);
      l.formats[key] = LearnedFormat(isPayment: false, examples: (l.formats[key]?.examples ?? 0) + 1);
      l.nb.learn(features(sender, raw), false);
      await _save(l);
      final same = await (_db.select(_db.transactions)..where((t) => t.source.equalsValue(TxnSource.sms) & t.rawSms.isNotNull())).get();
      for (final t in same) {
        if (t.id != txn.id && t.splitId == null && t.smsSender != null && formatKey(t.smsSender!, t.rawSms!) == key) {
          await _ledger.delete(t.id);
          removed++;
        }
      }
    }
    // A split entry stays: friends' balances depend on it.
    if (txn.splitId != null) return removed;
    await _ledger.delete(txn.id);
    return removed + 1;
  }

  /// A skipped SMS the user confirms isn't a payment (nothing to delete).
  Future<void> teachNotPaymentSms(RawSms sms) async {
    final l = await load();
    // Both keys: the narrow one so this exact message is always skipped even
    // when the rules do read it, and the broad one so a sender's run of
    // offers is covered. `decide` honours the broad one only where the rules
    // found nothing, so a skip can no longer bury real payments.
    final narrow = skipKey(sms.sender, sms.body);
    final broad = formatKey(sms.sender, sms.body);
    l.formats[narrow] = LearnedFormat(isPayment: false, examples: (l.formats[narrow]?.examples ?? 0) + 1);
    l.formats[broad] = LearnedFormat(isPayment: false, examples: (l.formats[broad]?.examples ?? 0) + 1);
    l.nb.learn(features(sms.sender, sms.body), false);
    await _save(l);
  }

  /// A skipped SMS the user says is a payment, with the values they confirmed.
  Future<void> teachPayment({
    required RawSms sms,
    required Paise amount,
    required String payee,
    required TxnDirection direction,
    required SpendCategory category,
  }) async {
    final l = await load();
    final key = formatKey(sms.sender, sms.body);
    l.formats[key] = LearnedFormat(
      isPayment: true,
      direction: direction,
      rule: ValueRule.learn(sms.body, amount, payee) ?? l.formats[key]?.rule,
      examples: (l.formats[key]?.examples ?? 0) + 1,
    );
    l.nb.learn(features(sms.sender, sms.body), true);
    l.merchants[SmsLearner.merchantKey(payee)] = category;
    await _save(l);
    await _ledger.addTaught(sms: sms, amount: amount, payee: payee, direction: direction, category: category);
  }

  /// The user corrected the payee or amount the rules read.
  Future<void> teachFix(Txn txn, {required Paise amount, required String payee}) async {
    await _ledger.fixValues(txn.id, amount: amount, payee: payee);
    final raw = txn.rawSms, sender = txn.smsSender;
    if (raw == null || sender == null) return;
    final l = await load();
    final key = formatKey(sender, raw);
    l.formats[key] = LearnedFormat(
      isPayment: true,
      direction: txn.direction,
      rule: ValueRule.learn(raw, amount, payee) ?? l.formats[key]?.rule,
      examples: (l.formats[key]?.examples ?? 0) + 1,
    );
    l.nb.learn(features(sender, raw), true);
    await _save(l);
  }

  /// The user picked a category: remember it for this merchant, and apply it
  /// to the merchant's other entries the user hasn't set by hand.
  Future<int> teachCategory(Txn txn, SpendCategory category) async {
    final l = await load();
    l.merchants[SmsLearner.merchantKey(txn.payee)] = category;
    await _save(l);
    return (_db.update(_db.transactions)..where((t) => t.payee.equals(txn.payee) & t.categoryByUser.equals(false) & t.id.equals(txn.id).not()))
        .write(TransactionsCompanion(category: Value(category.name)));
  }

  /// Confirms a message the rules got right, so the classifier also learns what payments look like.
  Future<void> confirm(Txn txn) async {
    if (txn.rawSms == null || txn.smsSender == null) return;
    final l = await load();
    l.nb.learn(features(txn.smsSender!, txn.rawSms!), true);
    await _save(l);
  }

  Future<void> forgetAll() async {
    for (final k in [_formatsKey, _merchantsKey, _nbKey]) {
      await _settings.setValue(k, '');
    }
  }
}
