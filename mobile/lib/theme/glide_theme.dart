import 'package:flutter/material.dart';

import 'tokens.dart';

export 'tokens.dart' show GlideColors, buildGlideTheme, sora;

class GlideTheme {
  static GlideColors of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? GlideColors.dark : GlideColors.light;
  }
}
