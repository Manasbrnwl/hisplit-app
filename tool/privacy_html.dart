// Writes docs/privacy.html from lib/core/privacy_policy.dart, so the hosted
// policy and the in-app one never drift apart. Run: dart run tool/privacy_html.dart
import 'dart:convert';
import 'dart:io';

import 'package:hisplit/core/privacy_policy.dart';

void main() {
  const e = HtmlEscape(HtmlEscapeMode.element);
  final sections = privacySections.map((s) => '<h2>${e.convert(s.$1)}</h2>\n<p>${e.convert(s.$2)}</p>').join('\n');
  File('docs/privacy.html').writeAsStringSync('''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Hisplit privacy policy</title>
<style>
  :root { color-scheme: light dark; --bg: #f2f2f4; --fg: #0b0b0f; --muted: #6b6b76; --brand: #2130e8; }
  @media (prefers-color-scheme: dark) { :root { --bg: #0b0b0f; --fg: #f2f2f4; --muted: #a0a0aa; --brand: #6b78ff; } }
  body { margin: 0; background: var(--bg); color: var(--fg); font: 16px/1.6 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }
  main { max-width: 680px; margin: 0 auto; padding: 48px 20px 80px; }
  h1 { font-size: 32px; letter-spacing: -0.02em; margin: 0 0 4px; }
  h1 span { color: var(--brand); }
  .updated { color: var(--muted); margin: 0 0 32px; }
  h2 { font-size: 19px; margin: 32px 0 6px; }
  p { margin: 0; }
</style>
</head>
<body>
<main>
<h1>Hisplit<span>.</span> privacy policy</h1>
<p class="updated">Updated ${e.convert(privacyUpdated)}</p>
$sections
</main>
</body>
</html>
''');
  stdout.writeln('wrote docs/privacy.html');
}
