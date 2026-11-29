import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which tab the shell is showing.
///
/// It lives here rather than in the shell's own State so that a screen
/// pushed on top of it can ask for a tab before popping. The warnings
/// screen's "Open the plan" needs exactly that: popping alone returns to
/// whichever tab the user came from, which is how that button ended up
/// landing people back on Home.
class ShellTab extends Notifier<int> {
  @override
  int build() => home;

  static const home = 0;
  static const plan = 1;
  static const insights = 2;
  static const people = 3;

  void go(int index) => state = index;
}

final shellTabProvider = NotifierProvider<ShellTab, int>(ShellTab.new);
