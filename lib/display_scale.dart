import 'dart:math' as math;
import 'dart:ui';

double desktopInterfaceScale(Size viewport) =>
    math.min(viewport.width / 1160, viewport.height / 710).clamp(1.0, 1.8);
