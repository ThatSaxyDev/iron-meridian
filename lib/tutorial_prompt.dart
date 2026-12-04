import 'package:flutter/material.dart';

import 'field_tutorial.dart';
import 'rail_ui.dart';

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
        return 'Select $gun, tap the marked pad, then tap Build.';
      }
      if (touchBrowser) return 'Select $gun, then tap the marked pad.';
      return 'Select $gun [$key], then click the marked pad.';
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
