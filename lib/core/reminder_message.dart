import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'money.dart';

/// One line of a friend's ledger, oldest or newest first. [title] is worded
/// for the friend reading the reminder ("You paid back", "Cab (you paid)").
typedef LedgerLine = ({DateTime at, String title, Paise delta});

/// The lines that make up what's still open: everything after the last
/// moment their balance was zero or in their favour. Oldest first.
List<LedgerLine> openItems(List<LedgerLine> lines) {
  final sorted = [...lines]..sort((a, b) => a.at.compareTo(b.at));
  var running = 0;
  var start = 0;
  for (var i = 0; i < sorted.length; i++) {
    running += sorted[i].delta;
    if (running <= 0) start = i + 1;
  }
  return sorted.sublist(start);
}

/// A `upi://pay` link any UPI app opens with the payee and amount filled in.
String upiPayLink({required String vpa, required String payeeName, required Paise amount, String? note}) {
  final q = {
    'pa': vpa,
    'pn': payeeName,
    'am': (amount / 100).toStringAsFixed(2),
    'cu': 'INR',
    if (note != null && note.isNotEmpty) 'tn': note,
  };
  return 'upi://pay?${q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';
}

@immutable
class ReminderMessage {
  const ReminderMessage({required this.subject, required this.text, required this.html});
  final String subject;
  final String text;
  final String html;
}

String defaultReminderNote({required String friendFirst, required Paise amount}) =>
    'Hi $friendFirst, a quick nudge for the ${formatInr(amount)} from our shared bills. Whenever you get a moment.';

/// Builds the email (and the share-sheet text, which is [ReminderMessage.text]).
ReminderMessage composeReminder({
  required String note,
  required Paise amount,
  required List<LedgerLine> items,
  String? senderName,
  String? payLink,
  String? senderVpa,
}) {
  final day = DateFormat('d MMM');
  final subject = items.length == 1
      ? 'Quick reminder: ${formatInr(amount)} for ${items.single.title}'
      : 'Quick reminder: ${formatInr(amount)} from our shared bills';

  String lineAmount(LedgerLine l) => l.delta >= 0 ? formatInr(l.delta) : '−${formatInr(-l.delta)}';
  String lineLabel(LedgerLine l) => '${l.title} (${day.format(l.at)})';

  final text = StringBuffer()
    ..writeln(note.trim())
    ..writeln();
  if (items.isNotEmpty) {
    for (final l in items) {
      text.writeln('• ${lineLabel(l)}: ${lineAmount(l)}');
    }
    text.writeln();
  }
  text.writeln('Total: ${formatInr(amount)}');
  if (senderVpa != null) text.writeln('Pay to UPI ID: $senderVpa');
  if (payLink != null) text.writeln('Pay link: $payLink');
  text
    ..writeln()
    ..write(senderName == null ? 'Sent with Hisplit' : '$senderName, via Hisplit');

  const e = HtmlEscape(HtmlEscapeMode.element);
  const attr = HtmlEscape(HtmlEscapeMode.attribute);
  final rows = items
      .map((l) => '<tr><td style="padding:6px 0;color:#3a3a42">${e.convert(lineLabel(l))}</td>'
          '<td style="padding:6px 0;text-align:right;color:${l.delta >= 0 ? '#0b0b0f' : '#1a8a50'};white-space:nowrap">${e.convert(lineAmount(l))}</td></tr>')
      .join();
  final html = '''
<div style="font-family:-apple-system,Roboto,Segoe UI,Helvetica,Arial,sans-serif;max-width:480px;color:#0b0b0f;font-size:15px;line-height:1.5">
<p style="margin:0 0 16px">${e.convert(note.trim()).replaceAll('\n', '<br>')}</p>
<table style="width:100%;border-collapse:collapse;font-size:14px">$rows
<tr><td style="padding:12px 0 0;border-top:1px solid #e4e4e8;font-weight:600">Total</td>
<td style="padding:12px 0 0;border-top:1px solid #e4e4e8;text-align:right;font-weight:600;font-size:18px">${e.convert(formatInr(amount))}</td></tr>
</table>
${payLink == null ? '' : '<p style="margin:20px 0 6px"><a href="${attr.convert(payLink)}" style="display:inline-block;background:#0b0b0f;color:#ffffff;text-decoration:none;padding:12px 20px;border-radius:12px;font-weight:600">Pay ${e.convert(formatInr(amount))} with UPI</a></p>'}
${senderVpa == null ? '' : '<p style="margin:6px 0 0;color:#6b6b76;font-size:13px">Or pay to UPI ID <b>${e.convert(senderVpa)}</b></p>'}
<p style="margin:24px 0 0;color:#9a9aa3;font-size:12px">${e.convert(senderName == null ? 'Sent with Hisplit' : '$senderName, via Hisplit')}</p>
</div>''';

  return ReminderMessage(subject: subject, text: text.toString(), html: html);
}

/// RFC 2822 message with text and HTML parts, ready for Gmail's `raw` field.
String buildMime({required String to, required String subject, required String text, required String html, String? fromName, String? fromEmail}) {
  const boundary = 'hisplit-alt-boundary';
  String b64(String s) => base64.encode(utf8.encode(s));
  String wrapped(String s) => RegExp('.{1,76}').allMatches(b64(s)).map((m) => m.group(0)).join('\r\n');
  final from = fromEmail == null ? null : (fromName == null ? fromEmail : '=?UTF-8?B?${b64(fromName)}?= <$fromEmail>');
  return [
    if (from != null) 'From: $from',
    'To: $to',
    'Subject: =?UTF-8?B?${b64(subject)}?=',
    'MIME-Version: 1.0',
    'Content-Type: multipart/alternative; boundary="$boundary"',
    '',
    '--$boundary',
    'Content-Type: text/plain; charset="UTF-8"',
    'Content-Transfer-Encoding: base64',
    '',
    wrapped(text),
    '--$boundary',
    'Content-Type: text/html; charset="UTF-8"',
    'Content-Transfer-Encoding: base64',
    '',
    wrapped(html),
    '--$boundary--',
    '',
  ].join('\r\n');
}

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
bool looksLikeEmail(String s) => _emailRe.hasMatch(s.trim());
