import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

bool get isNativeMobile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

double desktopInterfaceScale(Size viewport) =>
    math.min(viewport.width / 1160, viewport.height / 710).clamp(1.0, 1.8);

double desktopMenuScale(Size viewport) =>
    math.min(viewport.width / 1050, viewport.height / 580).clamp(1.0, 2.55);
