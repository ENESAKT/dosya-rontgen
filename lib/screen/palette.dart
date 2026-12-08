// Colours that are not in lib/app/ui.dart (class C).
import 'package:flutter/material.dart';

import '../checks/check.dart';
import 'ui.dart';

class P {
  static const green = Color(0xFF2F7A4B);
  static const greenBg = Color(0xFFE1F0E6);
  static const greenLine = Color(0xFFBBD8C3);
  static const redLine = Color(0xFFE3B8AE);
  static const amberLine = Color(0xFFE8D08E);
  static const tealLine = Color(0xFFB5D3DC);
}

/// Group colour: identity only (never a result).
Color groupColor(CheckGroup g) => switch (g) {
  CheckGroup.nameTricks => const Color(0xFF2E62A8),
  CheckGroup.packageType => const Color(0xFF94385F),
  CheckGroup.documentContent => const Color(0xFF8A5A22),
  CheckGroup.fingerprint => const Color(0xFF4A4540),
};

/// Colour set for one status: text colour, soft background, border.
class StatusLook {
  const StatusLook(this.fg, this.bg, this.line, this.label);
  final Color fg, bg, line;
  final String label;
}

StatusLook statusLook(CheckStatus s) => switch (s) {
  CheckStatus.passed => const StatusLook(
    P.green,
    P.greenBg,
    P.greenLine,
    'Geçti',
  ),
  CheckStatus.caught => const StatusLook(C.red, C.redBg, P.redLine, 'Takıldı'),
  CheckStatus.warning => const StatusLook(
    C.amber,
    C.amberBg,
    P.amberLine,
    'Dikkat',
  ),
  CheckStatus.notNeeded => const StatusLook(
    C.calm,
    C.calmBg,
    P.tealLine,
    'Gerekmedi',
  ),
};

IconData statusIcon(CheckStatus s) => switch (s) {
  CheckStatus.passed => Icons.check_rounded,
  CheckStatus.caught => Icons.close_rounded,
  CheckStatus.warning => Icons.priority_high_rounded,
  CheckStatus.notNeeded => Icons.remove_rounded,
};

/// A simple icon per group.
IconData groupIcon(CheckGroup g) => switch (g) {
  CheckGroup.nameTricks => Icons.text_fields_rounded,
  CheckGroup.packageType => Icons.inventory_2_outlined,
  CheckGroup.documentContent => Icons.description_outlined,
  CheckGroup.fingerprint => Icons.fingerprint_rounded,
};
