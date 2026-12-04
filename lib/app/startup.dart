import 'dart:math' as math;

import 'package:flame_splash_screen/flame_splash_screen.dart';
import 'package:flutter/material.dart';

import '../ui/rail_ui.dart';

class Startup extends StatefulWidget {
  const Startup({super.key, required this.home});
  final Widget home;

  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _creator = ResizeImage(
    AssetImage('assets/branding/godkiishi_wordmark_v1.png'),
    width: 1040,
  );
  static const _layers = [
    AssetImage('assets/layer1.png', package: 'flame_splash_screen'),
    AssetImage('assets/layer2.png', package: 'flame_splash_screen'),
    AssetImage('assets/layer3.png', package: 'flame_splash_screen'),
  ];
  late final AnimationController _intro;
  bool _ready = false;
  bool _foreground = true;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _intro =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 4000),
          animationBehavior: AnimationBehavior.preserve,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) _open();
        });
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  Future<void> _prepare() async {
    if (!mounted) return;
    await Future.wait([
      precacheImage(_creator, context),
      for (final layer in _layers) precacheImage(layer, context),
    ]);
    if (!mounted) return;
    setState(() => _ready = true);
    if (_foreground) _intro.forward();
  }

  void _open() {
    if (!mounted || !_foreground || _opened) return;
    setState(() => _opened = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_opened) return;
    setState(() => _foreground = state == AppLifecycleState.resumed);
    if (!_foreground) {
      _intro.stop(canceled: false);
    } else if (_ready) {
      if (_intro.isCompleted) {
        _open();
      } else {
        _intro.forward();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_opened) return widget.home;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: consoleBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => Center(
            child: !_ready
                ? const SizedBox.shrink()
                : AnimatedBuilder(
                    animation: _intro,
                    builder: (context, _) {
                      final creator = _intro.value >= .5;
                      final beat = (_intro.value * 2) % 1;
                      final opacity = reduced
                          ? 1.0
                          : math.min(
                              1.0,
                              math.min(beat / .23, (1 - beat) / .19),
                            );
                      return Opacity(
                        opacity: opacity,
                        child: creator
                            ? Image(
                                key: const ValueKey('startup-godkiishi'),
                                image: _creator,
                                semanticLabel: 'godKiishi',
                                width: math.min(360, box.maxWidth * .72),
                              )
                            : Semantics(
                                key: const ValueKey('startup-flame'),
                                image: true,
                                label: 'Flame game engine',
                                child: SizedBox.square(
                                  dimension: math.min(
                                    230,
                                    box.biggest.shortestSide,
                                  ),
                                  child: FractionalTranslation(
                                    translation: const Offset(0, -92 / 667),
                                    child: TickerMode(
                                      enabled: _foreground && !reduced,
                                      child: reduced
                                          ? const AnimatedLogo(
                                              animation: AlwaysStoppedAnimation(
                                                1,
                                              ),
                                            )
                                          : const LogoComposite(),
                                    ),
                                  ),
                                ),
                              ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
