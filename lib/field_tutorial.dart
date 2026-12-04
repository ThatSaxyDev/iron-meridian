import 'dart:ui';

import 'operation.dart';

enum TutorialLesson {
  repeater,
  mortar,
  lance,
  dispatch,
  findTrain,
  inspectScout,
  openingFire,
  weapons,
  lanceFire,
  drive,
  finalRaid,
  complete;

  (Gun, List<int>)? get placement => switch (this) {
    repeater => (Gun.repeater, const [0, 2]),
    mortar => (Gun.mortar, const [1, 3]),
    lance => (Gun.lance, const [3, 1]),
    _ => null,
  };

  bool get holdsBattle => switch (this) {
    findTrain || weapons || drive => true,
    _ => false,
  };
}

// Use the existing Saltland chart with encounters authored for the drill.
final _drill = Mission(
  id: saltland.id,
  name: 'Saltland Field Tutorial',
  from: saltland.from,
  to: saltland.to,
  chart: saltland.chart,
  track: saltland.track,
  approaches: [
    RailPath([
      const Offset(96, 153),
      ...saltland.approaches.first.points.skip(1),
    ]),
    saltland.approaches.last,
  ],
  pads: saltland.pads,
  sectors: saltland.sectors,
  waves: const [
    Wave(0, 'SCOUT APPROACH', [(0, Lane.upper, Contact.scout)]),
    Wave(7, 'HEAVY CONTACT', [(0, Lane.lower, Contact.armor)]),
    Wave(26, 'FINAL PUSH', [
      (0, Lane.upper, Contact.scout),
      (1, Lane.lower, Contact.scout),
      (6, Lane.upper, Contact.scout),
      (8, Lane.lower, Contact.scout),
    ]),
  ],
);

class FieldTutorial extends Operation {
  FieldTutorial()
    : super(
        mission: _drill,
        supplies: Gun.repeater.cost + Gun.mortar.cost + Gun.lance.cost,
      );

  TutorialLesson _lesson = TutorialLesson.repeater;
  bool _lanceFired = false;
  TutorialLesson get lesson => _lesson;
  Gun? get requestedGun => lesson.placement?.$1;
  bool get openPlay => lesson == TutorialLesson.finalRaid;
  bool get canDispatch => lesson == TutorialLesson.dispatch;

  int? get suggestedPad {
    final placement = lesson.placement;
    if (placement == null) return null;
    return placement.$2.firstWhere((pad) => !towers.containsKey(pad));
  }

  Bogey? get scout =>
      lesson == TutorialLesson.inspectScout ? contacts.firstOrNull : null;

  Offset? get focusPoint => switch (lesson) {
    TutorialLesson.repeater ||
    TutorialLesson.mortar ||
    TutorialLesson.lance => mission.pads[suggestedPad!],
    TutorialLesson.findTrain => train.$1,
    TutorialLesson.inspectScout => scout?.at,
    _ => null,
  };

  bool acceptsPlacement(int pad, Gun gun) {
    final placement = lesson.placement;
    return openPlay ||
        (placement != null &&
            gun == placement.$1 &&
            placement.$2.contains(pad));
  }

  @override
  bool place(int pad, Gun gun) {
    if (!acceptsPlacement(pad, gun) || !super.place(pad, gun)) return false;
    _lesson = switch (lesson) {
      TutorialLesson.repeater => TutorialLesson.mortar,
      TutorialLesson.mortar => TutorialLesson.lance,
      TutorialLesson.lance => TutorialLesson.dispatch,
      _ => lesson,
    };
    return true;
  }

  @override
  bool upgrade(int pad) => openPlay && super.upgrade(pad);

  @override
  void recover(int pad) {
    if (openPlay) super.recover(pad);
  }

  @override
  void dispatch() {
    if (!canDispatch || paused) return;
    super.dispatch();
    _lesson = TutorialLesson.findTrain;
  }

  void confirmTrainView() {
    if (!paused && lesson == TutorialLesson.findTrain) {
      _lesson = TutorialLesson.inspectScout;
    }
  }

  @override
  void designate(Bogey? enemy) {
    super.designate(enemy);
    if (!paused &&
        enemy != null &&
        identical(enemy, scout) &&
        priority == enemy) {
      _lesson = TutorialLesson.openingFire;
    }
  }

  @override
  void transfer(Power mode) {
    if (openPlay) {
      super.transfer(mode);
      return;
    }
    final expected = switch (lesson) {
      TutorialLesson.weapons => Power.guns,
      TutorialLesson.drive => Power.drive,
      _ => null,
    };
    if (mode != expected) return;
    super.transfer(mode);
    if (power != mode) return;
    _lesson = mode == Power.guns
        ? TutorialLesson.lanceFire
        : TutorialLesson.finalRaid;
  }

  @override
  void tick(double dt) {
    if (paused || terminal || lesson.holdsBattle || scout != null) return;
    super.tick(dt);
    if (terminal) return;
    switch (lesson) {
      case TutorialLesson.openingFire when wave >= 2:
        _lesson = TutorialLesson.weapons;
      case TutorialLesson.lanceFire:
        _lanceFired |= rounds.any((round) => round.gun == Gun.lance);
        if (_lanceFired &&
            !contacts.any((contact) => contact.type == Contact.armor)) {
          _lesson = TutorialLesson.drive;
        }
      case TutorialLesson.finalRaid when nextWave == null && contacts.isEmpty:
        _lesson = TutorialLesson.complete;
        phase = Phase.won;
      default:
        break;
    }
  }
}
