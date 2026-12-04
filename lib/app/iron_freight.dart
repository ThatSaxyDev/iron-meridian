import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/dispatch_audio.dart';
import '../campaign/campaign_front.dart';
import '../campaign/campaign_progress.dart';
import '../campaign/menu_train.dart';
import '../gameplay/dispatch/dispatch_screen.dart';
import '../gameplay/dispatch/tutorial/tutorial_briefing.dart';
import '../gameplay/simulation/field_tutorial.dart';
import '../gameplay/simulation/operation.dart';
import '../ui/display_scale.dart';
import '../ui/rail_ui.dart';
import 'startup.dart';

Future<void> launchIronFreight() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) await BrowserContextMenu.disableContextMenu();
  if (isNativeMobile) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  final prefs = SharedPreferencesAsync();
  CampaignProgress? saved;
  try {
    saved = CampaignProgress.decode(await prefs.getString(_campaignKey));
  } catch (error) {
    debugPrint('Campaign checkpoint unavailable: $error');
  }
  var tutorialSeen = false;
  try {
    tutorialSeen = await prefs.getBool(_tutorialKey) ?? false;
  } catch (error) {
    debugPrint('Tutorial preference unavailable: $error');
  }
  runApp(
    IronFreight(
      initialProgress: saved,
      prefs: prefs,
      initialTutorialSeen: tutorialSeen,
    ),
  );
}

// Keep existing checkpoints readable after the title change.
const _campaignKey = 'iron_meridian.campaign.v1';
const _tutorialKey = 'iron_meridian.tutorial_seen.v1';

enum _Training { menu, briefing, guided, practice }

class IronFreight extends StatelessWidget {
  const IronFreight({
    super.key,
    required this.initialProgress,
    required this.prefs,
    this.initialTutorialSeen = false,
    this.audio,
  });
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;
  final bool initialTutorialSeen;
  final DispatchAudio? audio;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Iron Freight',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, fontFamily: consoleUiFont)
          .copyWith(
            scaffoldBackgroundColor: consoleBackground,
            iconButtonTheme: IconButtonThemeData(
              style: ButtonStyle(overlayColor: consoleControlOverlay),
            ),
            tooltipTheme: const TooltipThemeData(
              decoration: BoxDecoration(color: consoleBackground),
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              textStyle: TextStyle(
                color: consoleText,
                fontFamily: consoleUiFont,
                fontSize: 13,
              ),
            ),
            colorScheme: const ColorScheme.dark(
              primary: consoleAccent,
              onPrimary: consoleDarkInk,
              surface: consoleSurface,
              onSurface: consoleText,
            ),
          ),
      home: Startup(
        home: _Journey(initialProgress, prefs, initialTutorialSeen, audio),
      ),
    );
  }
}

class _Journey extends StatefulWidget {
  const _Journey(
    this.initialProgress,
    this.prefs,
    this.initialTutorialSeen,
    this.audio,
  );
  final DispatchAudio? audio;
  final bool initialTutorialSeen;
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;

  @override
  State<_Journey> createState() => _JourneyState();
}

class _JourneyState extends State<_Journey> with WidgetsBindingObserver {
  late final audio = widget.audio ?? DispatchAudio();
  late final Future<PackageInfo?> _release = _readRelease();

  Future<PackageInfo?> _readRelease() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (error) {
      debugPrint('Release information unavailable: $error');
      return null;
    }
  }

  late CampaignProgress? saved = widget.initialProgress;
  CampaignProgress? current;
  bool atlasOpen = false;
  Mission? replay;
  _Training? training;
  bool _campaignBriefing = false;
  late bool tutorialSeen = widget.initialTutorialSeen || saved != null;
  bool playing = false;
  String? saveWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    audio.foreground(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
    audio.menu(title: true);
    unawaited(audio.prepare());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    audio.foreground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(audio.dispose());
    super.dispose();
  }

  void _save(CampaignProgress checkpoint) {
    saved = checkpoint;
    unawaited(
      widget.prefs
          .setString(_campaignKey, checkpoint.encode())
          .then<void>(
            (_) {
              if (mounted && saveWarning != null) {
                setState(() => saveWarning = null);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (mounted) {
                setState(
                  () => saveWarning = 'Checkpoint storage is unavailable.',
                );
              }
            },
          ),
    );
  }

  void _menu() => setState(() {
    audio.console(ConsoleSound.close);
    training = null;
    playing = false;
    atlasOpen = false;
    replay = null;
    current = null;
    audio.menu(title: true);
  });

  void _dismissTutorial() {
    if (tutorialSeen) return;
    tutorialSeen = true;
    unawaited(
      widget.prefs
          .setBool(_tutorialKey, true)
          .catchError(
            (Object error) =>
                debugPrint('Tutorial preference unavailable: $error'),
          ),
    );
  }

  void _openTraining(_Training choice) => setState(() {
    audio.console(ConsoleSound.plot, pan: -.18);
    training = choice;
  });

  void _startCampaign() {
    if (tutorialSeen) {
      _openAtlas();
    } else {
      _briefTutorial(campaign: true);
    }
  }

  void _briefTutorial({required bool campaign}) {
    _campaignBriefing = campaign;
    _openTraining(_Training.briefing);
  }

  void _openAtlas() => setState(() {
    _dismissTutorial();
    training = null;
    audio.console(ConsoleSound.open, pan: -.22);
    current = null;
    replay = null;
    playing = false;
    atlasOpen = true;
    audio.menu(title: true);
  });

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => audio.userGesture(),
    child: Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) {
          audio.userGesture();
          if (training == null &&
              !playing &&
              event.logicalKey == LogicalKeyboardKey.keyM) {
            _toggleMute();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: _screen(),
    ),
  );

  void _toggleMute() => setState(() => audio.toggleMute(pan: .32));

  Widget _screen() {
    if (training == _Training.briefing) {
      return TutorialBriefing(
        onProceed: () => _openTraining(_Training.guided),
        onSkip: _campaignBriefing
            ? _openAtlas
            : () => _openTraining(_Training.menu),
      );
    }
    if (training == _Training.menu) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const MenuTrain(),
            ConsoleOverlay(
              label: 'SALTLAND',
              title: 'Training',
              body: const Text(
                'Learn dispatch and power orders in a guided raid, or run the full Saltland evacuation.',
                style: TextStyle(color: consoleMuted, fontSize: 16),
              ),
              actions: [
                CommandButton(
                  'Field tutorial',
                  primary: true,
                  onPressed: () => _briefTutorial(campaign: false),
                ),
                CommandButton(
                  'Free practice',
                  onPressed: () => _openTraining(_Training.practice),
                ),
                CommandButton('Back', quiet: true, onPressed: _menu),
              ],
            ),
          ],
        ),
      );
    }
    if (training != null || playing) {
      final guided = training == _Training.guided;
      final practiceMode = training == _Training.practice;
      final active = current;
      final practice = replay;
      final replayLeg = practice == null
          ? null
          : saved!.completed.indexOf(practice.id);
      return DispatchScreen(
        key: ValueKey(training?.name ?? practice?.id ?? active!.mission.id),
        audio: audio,
        createRun: guided
            ? FieldTutorial.new
            : practiceMode
            ? Operation.new
            : practice == null
            ? active!.open
            : () => saved!.replay(practice),
        leg: training != null ? null : replayLeg ?? active!.leg,
        onMenu: practice != null ? _openAtlas : _menu,
        saveWarning: saveWarning,
        onSkipTutorial: guided ? _openAtlas : null,
        onCleared: guided
            ? (_) => setState(_dismissTutorial)
            : active == null || practice != null
            ? null
            : (result) {
                setState(() => _save(active.finish(result)));
              },
        onContinue: guided || (active != null && practice == null)
            ? _openAtlas
            : null,
      );
    }
    if (atlasOpen) {
      return CampaignAtlas(
        progress: saved ?? initialCampaign,
        audio: audio,
        onBack: _menu,
        onDeploy: (mission) => setState(() {
          audio.console(ConsoleSound.plot, pan: .26);
          current = (saved ?? initialCampaign).choose(mission);
          _save(current!);
          playing = true;
        }),
        onReplay: (mission) => setState(() {
          audio.console(ConsoleSound.plot, pan: .26);
          replay = mission;
          playing = true;
        }),
        onRepair: () => setState(() {
          audio.play(Cue.upgrade);
          _save((saved ?? initialCampaign).repair());
        }),
        onRestart: () => setState(() => _save(initialCampaign)),
      );
    }
    return CampaignFront(
      release: _release,
      onPlan: _startCampaign,
      onTraining: () => _openTraining(_Training.menu),
      muted: audio.muted,
      onToggleMute: _toggleMute,
    );
  }
}
