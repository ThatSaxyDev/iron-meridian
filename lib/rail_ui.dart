import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'display_scale.dart';

const consoleBackground = Color(0xff000000);
const consoleSurface = Color(0xff080808);
const consoleText = Color(0xfff5f5f5);
const consoleMuted = Color(0xffb7b7b7);
const consoleAccent = Color(0xffffffff);
const consoleDarkInk = Color(0xff080808);
const consoleTrack = Color(0xff262626);
const consoleWarning = Color(0xffdedede);
const consoleDanger = Color(0xffeeeeee);

const consoleKeySurface = Color(0xb8000000);

const consoleUiFont = 'Chakra Petch';
const consoleSelectionUnderline = 5.0;

final consoleControlOverlay = WidgetStateProperty.resolveWith<Color?>((states) {
  if (states.contains(WidgetState.disabled)) return Colors.transparent;
  if (states.contains(WidgetState.pressed)) return const Color(0x52ffffff);
  if (states.contains(WidgetState.focused)) return const Color(0x45ffffff);
  if (states.contains(WidgetState.hovered)) return const Color(0x36ffffff);
  return Colors.transparent;
});

const consoleTitle = TextStyle(
  fontFamily: 'Oxanium',
  fontWeight: FontWeight.w600,
  color: consoleText,
  height: 1.04,
);

class ChartSurface extends StatelessWidget {
  const ChartSurface({
    super.key,
    required this.child,
    this.density = .68,
    this.blur = false,
  });

  final Widget child;
  final double density;
  final bool blur;
  static final _softFocus = ImageFilter.blur(sigmaX: 2, sigmaY: 2);

  @override
  Widget build(BuildContext context) {
    final panel = ColoredBox(
      color: consoleBackground.withValues(alpha: density),
      child: child,
    );
    if (!blur) return ClipRect(child: panel);
    return ClipRect(
      child: BackdropFilter(filter: _softFocus, child: panel),
    );
  }
}

class ConsoleLabel extends StatelessWidget {
  const ConsoleLabel(
    this.text, {
    super.key,
    this.color = consoleMuted,
    this.size = 11,
    this.maxLines = 1,
    this.underlined = false,
  });

  final String text;
  final Color color;
  final double size;
  final int maxLines;
  final bool underlined;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: consoleUiFont,
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: color,
      letterSpacing: .95,
      decoration: underlined ? TextDecoration.underline : null,
      decorationThickness: underlined ? consoleSelectionUnderline : null,
    ),
  );
}

ButtonStyle consolePrimaryFeedback(ButtonStyle style) => style.copyWith(
  overlayColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.pressed)
        ? consoleDarkInk.withValues(alpha: .14)
        : Colors.transparent,
  ),
  backgroundBuilder: (_, states, child) {
    final focused = states.contains(WidgetState.focused);
    if (!focused && !states.contains(WidgetState.hovered)) return child!;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child!,
        Positioned.fill(
          child: IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: consoleDarkInk.withValues(alpha: focused ? 1 : .65),
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  },
);

class CommandButton extends StatelessWidget {
  const CommandButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.hint = '',
    this.primary = false,
    this.selected = false,
    this.quiet = false,
    this.autofocus = false,
    this.height = 44,
    this.labelSize = 14,
    this.labelLines = 1,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String hint;
  final bool primary, selected, quiet, autofocus;
  final double height, labelSize;
  final int labelLines;

  @override
  Widget build(BuildContext context) {
    final scale = (labelSize / 14).clamp(1.0, 2.55);
    final ink = primary
        ? consoleDarkInk
        : selected
        ? consoleAccent
        : consoleText;
    final fill = primary
        ? consoleAccent
        : quiet
        ? Colors.transparent
        : consoleKeySurface;
    final style = TextButton.styleFrom(
      foregroundColor: ink,
      backgroundColor: fill,
      disabledForegroundColor: consoleMuted.withValues(alpha: .62),
      disabledBackgroundColor: Colors.transparent,
      minimumSize: Size(44, height),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.symmetric(
        horizontal: 12 * scale,
        vertical: 7 * scale,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(2)),
      ),
      textStyle: TextStyle(
        fontFamily: consoleUiFont,
        fontSize: labelSize,
        fontWeight: FontWeight.w600,
      ),
    );
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        autofocus: autofocus,
        style: primary
            ? consolePrimaryFeedback(style)
            : style.copyWith(overlayColor: consoleControlOverlay),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17 * scale),
              SizedBox(width: 8 * scale),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: labelLines,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: consoleUiFont,
                  fontSize: labelSize,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .12,
                  decoration: selected ? TextDecoration.underline : null,
                  decorationColor: selected && primary ? consoleDarkInk : null,
                  decorationThickness: selected
                      ? consoleSelectionUnderline
                      : null,
                ),
              ),
            ),
            if (hint.isNotEmpty) ...[
              SizedBox(width: 8 * scale),
              ConsoleLabel(
                hint,
                size: 10 * scale,
                color: primary ? consoleDarkInk : consoleMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ConsoleReading extends StatelessWidget {
  const ConsoleReading(
    this.label,
    this.value, {
    super.key,
    this.progress,
    this.color = consoleText,
    this.compact = false,
    this.scale = 1,
  });

  final String label, value;
  final double? progress;
  final Color color;
  final bool compact;
  final double scale;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label $value',
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsoleLabel(label, size: (compact ? 9 : 10) * scale),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: consoleUiFont,
            fontWeight: FontWeight.w600,
            height: 1.04,
            fontSize: (compact ? 17 : 24) * scale,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (progress case final fraction?) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 3,
            backgroundColor: consoleTrack,
            color: color,
          ),
        ],
      ],
    ),
  );
}

class ConsoleConfirmation extends StatelessWidget {
  const ConsoleConfirmation({
    super.key,
    required this.label,
    required this.title,
    required this.description,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
    this.onDismiss,
    this.details = const [],
  });

  final String label, title, description, cancelLabel, confirmLabel;
  final VoidCallback onCancel, onConfirm;
  final VoidCallback? onDismiss;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final mobile =
        !kIsWeb &&
        (platform == TargetPlatform.iOS || platform == TargetPlatform.android);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final desktop = !mobile && size.width >= 920 && size.height >= 540;
        final scale = desktop ? desktopMenuScale(size) : 1.0;
        return ConsoleOverlay(
          label: label,
          title: title,
          onDismiss: onDismiss,
          scaleDesktopPanel: desktop,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                description,
                style: TextStyle(
                  color: consoleMuted,
                  fontSize: 15 * scale,
                  height: 1.35,
                ),
              ),
              for (final (index, detail) in details.indexed) ...[
                SizedBox(height: (index == 0 ? 17 : 5) * scale),
                ConsoleLabel(detail, size: 11 * scale),
              ],
            ],
          ),
          actions: [
            CommandButton(
              cancelLabel,
              autofocus: true,
              primary: true,
              height: 44 * scale,
              labelSize: 14 * scale,
              onPressed: onCancel,
            ),
            CommandButton(
              confirmLabel,
              quiet: true,
              height: 44 * scale,
              labelSize: 14 * scale,
              onPressed: onConfirm,
            ),
          ],
        );
      },
    );
  }
}

/// The modal state of the chart console. The chart remains the backdrop,
/// with commands docked along its edge inside the safe area.
class ConsoleOverlay extends StatelessWidget {
  const ConsoleOverlay({
    super.key,
    required this.label,
    required this.title,
    required this.body,
    this.actions = const [],
    this.onDismiss,
    this.scaleDesktopPanel = false,
  });

  final String label, title;
  final Widget body;
  final List<Widget> actions;
  final VoidCallback? onDismiss;
  final bool scaleDesktopPanel;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ModalBarrier(
        color: const Color(0x53000000),
        dismissible: onDismiss != null,
        onDismiss: onDismiss,
        semanticsLabel: onDismiss == null ? null : 'Dismiss $title',
      ),
      SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final side =
                bounds.maxWidth >= 570 && bounds.maxWidth >= bounds.maxHeight;
            final compact = bounds.maxHeight < 470;
            final largeDesktop =
                scaleDesktopPanel &&
                bounds.maxWidth >= 920 &&
                bounds.maxHeight >= 540;
            final scale = largeDesktop ? desktopMenuScale(bounds.biggest) : 1.0;
            final width = largeDesktop
                ? math.min(bounds.maxWidth * .48, 450 * scale)
                : side
                ? (bounds.maxWidth * .48).clamp(350.0, 480.0)
                : bounds.maxWidth;
            final inset = compact ? 18.0 : 28 * scale;

            return Container(
              padding: largeDesktop
                  ? const EdgeInsets.only(right: 28)
                  : EdgeInsets.zero,
              alignment: side ? Alignment.centerRight : Alignment.bottomCenter,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: width,
                  height: side && !largeDesktop ? bounds.maxHeight : null,
                  child: ChartSurface(
                    key: const ValueKey('console-overlay-panel'),
                    density: largeDesktop ? .97 : .87,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: largeDesktop
                            ? Border.all(color: const Color(0xff37322b))
                            : null,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(inset),
                        child: Column(
                          mainAxisSize: side && !largeDesktop
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Flexible(
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ConsoleLabel(
                                      label,
                                      color: consoleAccent,
                                      size: 11 * scale,
                                    ),
                                    SizedBox(height: 8 * scale),
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        title,
                                        style: consoleTitle.copyWith(
                                          fontSize: compact ? 27 : 37 * scale,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: 13 * scale),
                                    body,
                                  ],
                                ),
                              ),
                            ),
                            if (actions.isNotEmpty) ...[
                              SizedBox(height: 14 * scale),
                              Wrap(
                                spacing: 8 * scale,
                                runSpacing: 6 * scale,
                                children: actions,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}
