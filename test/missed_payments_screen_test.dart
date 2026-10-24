import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisplit/core/money.dart';
import 'package:hisplit/data/db/database.dart';
import 'package:hisplit/features/learning/missed_payments_screen.dart';
import 'package:hisplit/sms/sms_channel.dart';
import 'package:hisplit/theme/app_theme.dart';

void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  MissedCandidate c(String body, int rs) => MissedCandidate(
        sms: RawSms(sender: 'AX-MYBANK-S', body: body, at: DateTime(2026, 10, 24, 10)),
        amount: rupees(rs),
        payee: '',
        direction: TxnDirection.debit,
      );

  testWidgets('shows one message at a time, skip moves on, then all caught up', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        missedCandidatesProvider.overrideWith((ref) async => [
              c('Your a/c was debited for Rs 450 at FRESH MART', 450),
              c('Txn of Rs 99 done on card 4821 at PLAYSTORE', 99),
            ]),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const MissedPaymentsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.textContaining('FRESH MART'), findsOneWidget);
    expect(find.textContaining('PLAYSTORE'), findsNothing); // only one at a time

    await tester.tap(find.text('Not sure, skip'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.textContaining('PLAYSTORE'), findsOneWidget);
    expect(find.textContaining('FRESH MART'), findsNothing);

    await tester.tap(find.text('Not sure, skip'));
    await tester.pumpAndSettle();
    expect(find.text('All caught up'), findsOneWidget);
    expect(find.textContaining('learned from 0 of 2'), findsOneWidget);
  });
}
