import 'package:flutter/material.dart';

import '../../simulation/field_tutorial.dart';
import '../../../ui/rail_ui.dart';

class TutorialPrompt extends StatelessWidget {
  const TutorialPrompt({
    super.key,
    required this.lesson,
    required this.nativeTouch,
    required this.touchBrowser,
    this.onLocate,
  });

  final TutorialLesson lesson;
  final bool nativeTouch, touchBrowser;
  final VoidCallback? onLocate;

  @override
  Widget build(BuildContext context) {
    final touch = nativeTouch || touchBrowser;
    String buildOrder(String gun, int key) {
      if (nativeTouch) {
        return 'Select $gun. Tap the marked pad only, then tap Build.';
      }
      if (touchBrowser) return 'Select $gun. Tap the marked pad only.';
      return 'Select $gun [$key]. Click the marked pad only.';
    }

    final (title, instruction) = switch (lesson) {
      TutorialLesson.repeater => (
        'Cover the upper road',
        buildOrder('Repeater', 1),
      ),
      TutorialLesson.mortar => (
        'Cover the lower road',
        buildOrder('Mortar', 3),
      ),
      TutorialLesson.lance => (
        'Prepare for heavy armor',
        buildOrder('Rail Lance', 2),
      ),
      TutorialLesson.dispatch => (
        'Send the train',
        nativeTouch
            ? 'Tap Dispatch.'
            : touchBrowser
            ? 'Tap Dispatch train.'
            : 'Choose Dispatch train [Enter].',
      ),
      TutorialLesson.findTrain => (
        'Find the train',
        touch
            ? 'Tap Train to return to the locomotive.'
            : 'Choose Train [F] to return to the locomotive.',
      ),
      TutorialLesson.inspectScout => (
        'Inspect the incoming scout',
        touch
            ? 'Tap the scout to prioritize it. Guns fire automatically in range.'
            : 'Click the scout to prioritize it. Guns fire automatically in range.',
      ),
      TutorialLesson.openingFire => (
        'Scout marked',
        'Watch the Repeater stop the scout as the train advances.',
      ),
      TutorialLesson.weapons => (
        'Power the Rail Lance',
        touch
            ? 'Tap Weapons. The train will coast while the Lance fires.'
            : 'Choose Weapons [C]. The train will coast while the Lance fires.',
      ),
      TutorialLesson.lanceFire => (
        'Rail Lance online',
        'Watch the Lance intercept the Bastion on the lower road.',
      ),
      TutorialLesson.drive => (
        'Restore traction',
        touch
            ? 'Tap Drive to get the train moving faster.'
            : 'Choose Drive [D] to get the train moving faster.',
      ),
      TutorialLesson.finalRaid => (
        'Hold both approaches',
        'Repel the final push. You have full command.',
      ),
      TutorialLesson.complete => ('Raid repelled', ''),
    };
    return Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: consoleTitle.copyWith(
                    color: consoleAccent,
                    fontSize: nativeTouch ? 14 : 19,
                  ),
                ),
                Text(
                  instruction,
                  style: TextStyle(fontSize: nativeTouch ? 12 : 14),
                ),
              ],
            ),
          ),
        ),
        if (onLocate != null) ...[
          const SizedBox(width: 4),
          CommandButton('Show me', quiet: true, onPressed: onLocate),
        ],
      ],
    );
  }
}

class TutorialControlOutline extends StatelessWidget {
  const TutorialControlOutline({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      if (active)
        const Positioned.fill(child: IgnorePointer(child: _OutlinePulse())),
    ],
  );
}

class _OutlinePulse extends StatefulWidget {
  const _OutlinePulse();

  @override
  State<_OutlinePulse> createState() => _OutlinePulseState();
}

class _OutlinePulseState extends State<_OutlinePulse>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final _opacity = _pulse
      .drive(CurveTween(curve: Curves.easeInOutSine))
      .drive(Tween(begin: 1.0, end: .25));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.reset();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: const DecoratedBox(
      decoration: BoxDecoration(
        border: Border.fromBorderSide(BorderSide(color: consoleAccent)),
      ),
    ),
  );
}
