import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'strings.dart';

/// Android back on a root screen (Muhammad's all-apps rule, 2026-12-29):
/// the first press shows a clear notice in the current language and stays,
/// a second press within 2 seconds exits. Used by the home shell and by
/// onboarding's first step; wizards and subpages step back normally and
/// never reach this.
class PressAgainToExit {
  DateTime? _lastPress;

  /// Forget any first press, for example after returning to the home tab
  /// from another tab: the next press is a first press again.
  void reset() => _lastPress = null;

  void handle(BuildContext context, S s) {
    final now = clock.now();
    final last = _lastPress;
    if (last != null && now.difference(last) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastPress = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.t('press_back_again_to_exit')),
          // The notice stays readable a little longer than the exit
          // window; a press after 2 seconds is a first press again
          // and shows it again, never a surprise exit.
          duration: const Duration(seconds: 4),
        ),
      );
  }
}
