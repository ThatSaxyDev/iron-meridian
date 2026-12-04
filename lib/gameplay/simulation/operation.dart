import 'dart:math' as math;
import 'dart:ui';

part 'missions/campaign_maps.dart';
part 'missions/campaign_expansion.dart';
part 'missions/campaign_world.dart';
part 'arsenal.dart';
part 'rail_combat.dart';
part 'interceptor_flight.dart';
part 'train_defense.dart';

const gate = Offset(1220, 350);
const field = Rect.fromLTWH(0, 0, 1320, 700);
const passengers = 48;
const sluice = Offset(604, 416);
const floodDuration = 9.0;
const floodCooldown = 34.0;
const maxGate = 100;
const maxTrainHull = 100;

enum HullCondition { sound, damaged, critical }

HullCondition hullCondition(int hull) => switch (hull) {
  <= 15 => HullCondition.critical,
  <= 45 => HullCondition.damaged,
  _ => HullCondition.sound,
};
const prefire = 1.20;
const mortarMinimumRange = 72.0;
double _refitSteps(int mark) => mark == 4 ? 2.5 : (mark - 1).toDouble();

double mortarBlastRadius(int mark) => 52 + 6 * _refitSteps(mark);
const driveSpeed = 8.4;
const coastSpeed = 2.35;

enum Power { drive, guns }

enum Phase { staging, running, won, lost }

enum Lane {
  upper('Knife Cut'),
  lower('Spillway');

  const Lane(this.label);
  final String label;
}

enum Gun {
  repeater('Repeater', 30, 145, 'Fast rounds · clears scouts and sappers'),
  lance(
    'Rail lance',
    60,
    222,
    'Pierces heavy armor or disables drives. Uses Weapons power.',
  ),
  mortar(
    'Mortar',
    45,
    255,
    'Delayed blast · clusters at range. Needs close cover.',
  ),
  arc(
    'Arc projector',
    40,
    142,
    'Chains between targets and disrupts jammers and shields.',
  ),
  flechette(
    'Flechette rack',
    35,
    116,
    'Three straight darts. Best against light contacts at close range.',
  ),
  tether('Tether winch', 50, 166, 'Harpoons one target and slows its advance.'),
  rocket(
    'Rocket battery',
    80,
    270,
    'Guided rocket with a tight blast. Uses Weapons power.',
  ),
  phalanx(
    'Phalanx',
    48,
    130,
    'Drive only · continuous fire leaves a lasting slowdown.',
  );

  const Gun(this.label, this.cost, this.range, this.description);
  static const phalanxShotInterval = .08;
  static const phalanxMagazine = 40;
  static const phalanxReloadTime = 1.0;
  final String label, description;
  bool get needsWeapons => this == lance || this == arc || this == rocket;
  bool get supportsDriveAim =>
      this == lance || this == repeater || this == flechette || this == tether;

  final int cost;
  final double range;

  double cycle({required bool powered, int mark = 1}) => switch (this) {
    Gun.lance => 2.8,
    Gun.repeater =>
      (powered ? .42 : .62) * (mark == 4 ? .83 : 1 - .07 * (mark - 1)),
    Gun.mortar => powered ? 2.8 : 3.65,
    Gun.arc => 1.65,
    Gun.flechette => powered ? .82 : 1.06,
    Gun.tether => 2.5 / math.min(mark, 3),
    Gun.rocket => 3.6,
    Gun.phalanx => phalanxShotInterval,
  };

  String get refitNote => switch (this) {
    Gun.repeater => 'Faster cycling',
    Gun.lance => 'Greater impact',
    Gun.mortar => 'Wider blast · Mk III leaves fire',
    Gun.arc => 'Longer chains and disruption',
    Gun.flechette => 'Tighter spread',
    Gun.tether => 'Another cable and longer hold',
    Gun.rocket => 'Wider blast · Mk III leaves fire',
    Gun.phalanx => 'Faster drive wear',
  };
}

enum Order { hull, drive }

enum Cue {
  repeater,
  trainRepeater,
  lance,
  mortar,
  mortarImpact,
  arc,
  arcLink,
  flechette,
  tether,
  tetherLatch,
  rocket,
  phalanx,
  rocketImpact,
  screenHit,
  repairLink,
  ramSurge,
  hit,
  disable,
  kill,
  breach,
  switchPower,
  drivePower,
  routeSwitch,
  relayOnline,
  dispatch,
  build,
  mountReady,
  upgrade,
  recover,
  supplies,
  rejected,
  wave,
  dock,
  delivery,
  defeat,
  railBrake,
  railStop,
  jam,
  flood,
  intercept,
  rearStrafe,
  trainHit,
  trainCritical,
  gunHit,
  railWarning,
  railFire,
  railCrash,
}

enum Contact {
  scout('Skiff', 48, 52, 11, 9, 8),
  interceptor('Interceptor', 62, 46, 18, 13, 11),
  jammer('Scrambler', 72, 37, 17, 16, 11),
  armor('Bastion', 128, 27, 29, 25, 15),
  demolition('Demolition', 88, 34, 13, 15, 13),
  ward('Shield carrier', 74, 30, 14, 16, 13),
  tender('Repair tender', 64, 34, 12, 15, 12),
  ram('Ram', 92, 31, 24, 21, 14),
  railRam('Ram Engine', 105, 58, 13, 6, 13),
  railPursuit('Pursuit Gun Train', 145, 45, 15, 9, 15),
  railBattery('Battery Train', 175, 41, 17, 11, 16),
  railBreaker('Armored Breaker', 245, 35, 24, 15, 18);

  const Contact(
    this.label,
    this.hp,
    this.speed,
    this.breach,
    this.salvage,
    this.radius,
  );
  final String label;
  final double hp, speed, radius;
  final int breach, salvage;
  bool get heavyArmor => this == armor || this == railBreaker;

  RailStock? get railStock => switch (this) {
    railRam => RailStock.ram,
    railPursuit => RailStock.pursuit,
    railBattery => RailStock.battery,
    railBreaker => RailStock.breaker,
    _ => null,
  };

  String get fieldNote => switch (this) {
    scout => 'Fast, light terminal attacker.',
    interceptor => 'Banks off the approach and fires in moving passes.',
    jammer => 'Slows nearby guns. Arc hits briefly shut off jamming.',
    armor => 'Heavy armor. Hits the terminal hardest.',
    demolition =>
      'Stops to destroy nearby guns. Disable its drive to interrupt it.',
    ward => 'Shields nearby allies. Arc and tether hits cut the field.',
    tender => 'Repairs one nearby ally at a time until its reserves run out.',
    ram => 'Charges at half hull. Disable its drive or slow it with a tether.',
    railRam => 'Fast engine that detonates against the last coach.',
    railPursuit =>
      'Brakes behind the train and lines up a shot at the rear coach.',
    railBattery => 'Targets exposed gun pads from a side-mounted battery car.',
    railBreaker => 'Roof plating resists mortars. Rams the train or terminal.',
  };
}

class RailPath {
  RailPath(
    this.points, {
    bool curved = false,
    int? switchNode,
    double curveTrim = 108,
  }) : _curved = curved {
    _add(points.first);
    for (var i = 1; i < points.length - 1; i++) {
      final corner = points[i];
      if (!curved) {
        _add(corner);
      } else {
        final incoming = corner - points[i - 1];
        final outgoing = points[i + 1] - corner;
        final inHeading = incoming / incoming.distance;
        final outHeading = outgoing / outgoing.distance;
        final trim = math.min(
          curveTrim,
          math.min(incoming.distance, outgoing.distance) *
              (curveTrim > 108 ? .34 : .29),
        );
        final isTurnout = i == switchNode;
        final startTrim = isTurnout
            ? math.min(155.0, incoming.distance * .43)
            : trim;
        final endTrim = isTurnout
            ? math.min(155.0, outgoing.distance * .43)
            : trim;
        final start = corner - inHeading * startTrim;
        final end = corner + outHeading * endTrim;
        _add(start);
        if (isTurnout) {
          // Commit at the shared approach, before the two curves diverge.
          _nodeLengths.add(total);
          _turnoutSample = _drawingPoints.length - 1;
        }
        for (var step = 1; step <= 24; step++) {
          final t = step / 24;
          final u = 1 - t;
          _add(start * (u * u) + corner * (2 * u * t) + end * (t * t));
        }
        if (isTurnout) continue;
      }
      _nodeLengths.add(total);
    }
    _add(points.last);
    _nodeLengths.add(total);
  }

  RailPath._projected(this.points, RailPath source, double scale)
    : _curved = source._curved {
    _turnoutSample = source._turnoutSample;
    for (final point in source._drawingPoints) {
      _add(Offset(point.dx * scale, point.dy));
    }
    for (final length in source._nodeLengths) {
      _nodeLengths.add(source._remapDistance(length, this));
    }
  }

  RailPath _stretchX(double scale) => scale == 1
      ? this
      : RailPath._projected(
          [for (final point in points) Offset(point.dx * scale, point.dy)],
          this,
          scale,
        );

  double _remapDistance(double distance, RailPath projected) {
    if (identical(this, projected)) return distance;
    if (distance >= total) return projected.total;
    final segment = _segment(distance);
    final original = _distances[segment - 1];
    final projectedStart = projected._distances[segment - 1];
    final fraction = (distance - original) / (_distances[segment] - original);
    return projectedStart +
        (projected._distances[segment] - projectedStart) * fraction;
  }

  final List<Offset> points;
  final bool _curved;
  int? _turnoutSample;
  final _drawingPoints = <Offset>[];
  final _distances = <double>[0];
  final _nodeLengths = <double>[0];
  List<double> get lengths => _nodeLengths;
  double get total => _distances.last;

  void _add(Offset point) {
    if (_drawingPoints.isNotEmpty) {
      final length = (_drawingPoints.last - point).distance;
      if (length == 0) return;
      _distances.add(total + length);
    }
    _drawingPoints.add(point);
  }

  Path alignment({double from = 0, double? to}) {
    final (start, _) = sample(from);
    final line = Path()..moveTo(start.dx, start.dy);
    final end = math.min(total, to ?? total);
    if (end <= from) return line;
    for (
      var i = _segment(from);
      i < _drawingPoints.length && _distances[i] < end;
      i++
    ) {
      final point = _drawingPoints[i];
      line.lineTo(point.dx, point.dy);
    }
    final (last, _) = sample(end);
    return line..lineTo(last.dx, last.dy);
  }

  int _segment(double distance) {
    var low = 1;
    var high = _distances.length - 1;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (_distances[middle] < distance) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  double _segmentFraction(int segment, double distance) =>
      (math.min(distance, total) - _distances[segment - 1]) /
      (_distances[segment] - _distances[segment - 1]);

  Offset _pointAt(double distance) {
    if (distance >= total) return points.last;
    final i = _segment(distance);
    final start = _drawingPoints[i - 1];
    return start + (_drawingPoints[i] - start) * _segmentFraction(i, distance);
  }

  late final _tangents = List.generate(_drawingPoints.length, _tangent);

  (Offset, double) sample(double distance) {
    final i = _segment(distance);
    final start = _drawingPoints[i - 1];
    final delta = _drawingPoints[i] - start;
    // Negative offsets place coaches on the straight approach to the depot.
    final t = _segmentFraction(i, distance);
    final at = distance >= total ? points.last : start + delta * t;
    final heading = _curved
        ? Offset.lerp(_tangents[i - 1], _tangents[i], t.clamp(0, 1))!
        : delta;
    return (at, math.atan2(heading.dy, heading.dx));
  }

  (double, double) _nearest(Offset point) {
    var shortest = double.infinity;
    var distance = 0.0;
    for (var i = 1; i < _drawingPoints.length; i++) {
      final start = _drawingPoints[i - 1];
      final edge = _drawingPoints[i] - start;
      final delta = point - start;
      final along =
          ((delta.dx * edge.dx + delta.dy * edge.dy) / edge.distanceSquared)
              .clamp(0.0, 1.0);
      final separation = (delta - edge * along).distanceSquared;
      if (separation < shortest) {
        shortest = separation;
        distance = _distances[i - 1] + edge.distance * along;
      }
    }
    return (distance, math.sqrt(shortest));
  }

  double distanceTo(Offset point) => _nearest(point).$2;
  (Offset, double) nearestPose(Offset point) => sample(_nearest(point).$1);

  Offset _tangent(int index) {
    final point = _drawingPoints[index];
    if (index == 0) return _direction(_drawingPoints[1] - point);
    final incoming = _direction(point - _drawingPoints[index - 1]);
    if (index == _drawingPoints.length - 1 || index == _turnoutSample) {
      return incoming;
    }
    return _direction(incoming + _direction(_drawingPoints[index + 1] - point));
  }

  Offset _direction(Offset delta) => delta / delta.distance;
}

final transit = RailPath(const [
  Offset(70, 351),
  Offset(319, 351),
  Offset(496, 321),
  Offset(630, 321),
  Offset(755, 348),
  Offset(854, 381),
  Offset(990, 350),
  gate,
], curved: true);
final approaches = [
  RailPath(const [
    Offset(24, 153),
    Offset(210, 153),
    Offset(335, 206),
    Offset(474, 209),
    Offset(591, 165),
    Offset(705, 165),
    Offset(826, 235),
    Offset(977, 350),
    gate,
  ]),
  RailPath(const [
    Offset(24, 547),
    Offset(219, 548),
    Offset(349, 491),
    Offset(506, 491),
    Offset(635, 530),
    Offset(755, 500),
    Offset(883, 429),
    Offset(977, 350),
    gate,
  ]),
];

double get floodStart => approaches[Lane.lower.index].lengths[2];
double get floodEnd => approaches[Lane.lower.index].lengths[5];

double get interceptFork => approaches[Lane.upper.index].lengths[2];
Offset get interceptTurn => approaches[Lane.upper.index].points[2];

const hardpoints = [
  Offset(147, 222),
  Offset(156, 475),
  Offset(314, 279),
  Offset(326, 422),
  Offset(516, 240),
  Offset(524, 418),
  Offset(706, 248),
  Offset(686, 452),
  Offset(866, 302),
  Offset(837, 439),
  Offset(1035, 259),
  Offset(1053, 436),
];

const waves = [
  Wave(0, 'CONTACT AT KNIFE CUT', [
    (0, Lane.upper, Contact.scout),
    (2.4, Lane.upper, Contact.interceptor),
    (5, Lane.lower, Contact.scout),
    (7, Lane.upper, Contact.interceptor),
    (9, Lane.lower, Contact.scout),
    (11, Lane.lower, Contact.scout),
  ]),
  Wave(29, 'HEAVY CONTACT', [
    (0, Lane.lower, Contact.armor),
    (1.8, Lane.upper, Contact.scout),
    (4, Lane.upper, Contact.interceptor),
    (6, Lane.lower, Contact.scout),
    (8.5, Lane.upper, Contact.ward),
    (10.5, Lane.lower, Contact.scout),
    (12.5, Lane.upper, Contact.scout),
    (15, Lane.lower, Contact.scout),
  ]),
  Wave(
    62,
    'SIGNAL JAM',
    [
      (0, Lane.upper, Contact.jammer),
      (1.5, Lane.lower, Contact.jammer),
      (4, Lane.upper, Contact.interceptor),
      (5, Lane.lower, Contact.scout),
      (7, Lane.upper, Contact.interceptor),
      (9, Lane.lower, Contact.armor),
      (11, Lane.upper, Contact.interceptor),
      (14, Lane.upper, Contact.armor),
      (15, Lane.lower, Contact.scout),
      (17, Lane.lower, Contact.jammer),
    ],
    rail: [RailColumn(6, _railScouts)],
  ),
  Wave(
    98,
    'BREACH GROUP',
    [
      (0, Lane.upper, Contact.ram),
      (1.4, Lane.lower, Contact.armor),
      (4, Lane.upper, Contact.jammer),
      (5, Lane.lower, Contact.scout),
      (6, Lane.upper, Contact.interceptor),
      (8, Lane.lower, Contact.tender),
      (10, Lane.upper, Contact.scout),
      (11, Lane.lower, Contact.scout),
      (14, Lane.upper, Contact.armor),
      (16, Lane.lower, Contact.armor),
      (18, Lane.upper, Contact.scout),
      (18.4, Lane.lower, Contact.scout),
    ],
    rail: [RailColumn(8, _railArmorColumn)],
  ),
  Wave(
    135,
    'LAST ASSAULT',
    [
      (0, Lane.upper, Contact.armor),
      (1, Lane.lower, Contact.armor),
      (2, Lane.upper, Contact.armor),
      (4, Lane.lower, Contact.jammer),
      (5, Lane.upper, Contact.jammer),
      (6, Lane.lower, Contact.scout),
      (8, Lane.upper, Contact.scout),
      (10, Lane.lower, Contact.armor),
      (11, Lane.upper, Contact.interceptor),
      (12, Lane.lower, Contact.scout),
      (13, Lane.upper, Contact.armor),
      (15, Lane.lower, Contact.armor),
      (16.5, Lane.upper, Contact.jammer),
      (18, Lane.lower, Contact.scout),
    ],
    rail: [RailColumn(6, _railArmorColumn)],
  ),
];

class Wave {
  const Wave(
    this.at,
    this.name,
    this.contacts, {
    this.rear = const [],
    this.rail = const [],
    this.bypassContacts,
  });

  final double at;
  final String name;
  final List<(double, Lane, Contact)> contacts;
  final List<(double, Lane, Contact)>? bypassContacts;
  final List<RearColumn> rear;
  final List<RailColumn> rail;

  List<(double, Lane, Contact)> contactsOn({required bool bypass}) =>
      bypass ? bypassContacts ?? contacts : contacts;
}

class RearColumn {
  const RearColumn(this.delay, this.lane, this.alongClearedRail, this.count);

  final double delay;
  final Lane lane;
  // Zero is near the opening battery. One is just behind the last wagon.
  final double alongClearedRail;
  final int count;
}

class RearArrival {
  RearArrival(this.entrance, this._opensAt, this._count);

  static const spacing = .9;
  final RaidEntrance entrance;
  final double _opensAt;
  final int _count;
  int _released = 0;

  int get remaining => _count - _released;
  double opensIn(double elapsed) =>
      math.max(0, _opensAt + _released * spacing - elapsed);
}

class RoadReinforcement {
  RoadReinforcement(this.entrance, this._opensAt, this._stage);

  static const _contacts = [Contact.armor, Contact.scout];
  static const _spacing = 2.4;
  final RaidEntrance entrance;
  final double _opensAt;
  final int _stage;
  int _released = 0;

  int get remaining => _contacts.length - _released;
  double opensIn(double elapsed) =>
      math.max(0, _opensAt + _released * _spacing - elapsed);
}

class Bogey {
  Bogey(
    this.id,
    this.lane,
    this.type, {
    RailPath? path,
    this._railRoute,
    this.railCutoff = false,
    this.interceptAfter,
    this.paysSalvage = true,
    this.salvageBonus = 0,
    this.rearPursuit = false,
    double? hull,
  }) : _route = path ?? approaches[lane.index],
       maxHp = hull ?? type.hp,
       hp = hull ?? type.hp;
  final int id;
  final Lane lane;
  final Contact type;
  final double? interceptAfter;
  final bool paysSalvage;
  final int salvageBonus;
  final bool rearPursuit;
  bool get scouting => rearPursuit && (_flight?.scoutRemaining ?? 1) > 0;
  RailStock? get railStock => type.railStock;
  bool get onRails => railStock != null;
  bool railAttackingTrain = false;
  Tower? demolitionTarget;
  double progress = 0;
  final double maxHp;
  double hp;
  double get hullFraction => (hp / maxHp).clamp(0.0, 1.0);
  double motionSpeed = 0;
  double flash = 0;
  double suppressed = 0;
  double tetherRemaining = 0;
  Offset? tetherPost;
  Tower? tetherOwner;
  bool tetherDrive = false;
  double driveStress = 0;
  double driveStagger = 0;
  double driveRecovery = 0;
  double _driveWear = 0;
  double get driveWear => _driveWear;
  double get _driveWearLimit => type.heavyArmor ? .20 : .30;
  Offset get drivePoint =>
      at - Offset.fromDirection(pose.$2, type.radius * .58);
  double repairDelay = 0;
  double repairReserve = 24;
  bool surged = false;
  double get driveFactor => disabled
      ? .38
      : tetherRemaining > 0
      ? (tetherDrive ? .31 : .48)
      : driveStagger > 0
      ? .60
      : (surged ? 1.65 : 1) * (1 - _driveWear);
  Offset? pursuit;
  double pursuitHeading = 0;
  _InterceptorFlight? _flight;
  bool get evading => (_flight?.evasionRemaining ?? 0) > 0;
  bool get strafing => _flight?.burst != null;
  bool get fliesAttackPass => type == Contact.interceptor || rearPursuit;
  double get attackWindup => type == Contact.demolition
      ? Operation.demolitionWindup
      : fliesAttackPass
      ? interceptorWindup
      : prefire;
  double windup = 0;
  double reload = 0;
  bool disabled = false;
  bool alive = true;
  final RailPath _route;
  final RailPath Function()? _railRoute;
  final bool railCutoff;
  RailPath get route => _railRoute?.call() ?? _route;
  (Offset, double) get pose {
    final point = pursuit;
    return point == null ? route.sample(progress) : (point, pursuitHeading);
  }

  (RailPath, double, Offset)? _trackPosition;

  Offset get at {
    if (pursuit case final position?) return position;
    final path = route;
    final cached = _trackPosition;
    if (cached != null && identical(cached.$1, path) && cached.$2 == progress) {
      return cached.$3;
    }
    final position = path._pointAt(progress);
    _trackPosition = (path, progress, position);
    return position;
  }

  // Towers and rail guns can query the same consist several times in one tick.
  // The route can also change at a turnout without the train advancing.
  (RailPath, double, List<Offset>)? _bodyCache;

  List<Offset> _railCenters(RailStock stock) {
    final path = route;
    final cached = _bodyCache;
    if (cached != null && identical(cached.$1, path) && cached.$2 == progress) {
      return cached.$3;
    }
    final centers = [
      for (final offset in stock.carOffsets) path._pointAt(progress - offset),
    ];
    _bodyCache = (path, progress, centers);
    return centers;
  }

  Iterable<(Offset, double)> get bodies sync* {
    yield (at, type.radius);
    if (railStock case final stock?) {
      for (final center in _railCenters(stock)) {
        yield (center, stock.carRadius);
      }
    }
  }

  double _sweptBodyEntry(Offset start, Offset end, Rect sweep) {
    final engine = at;
    final stock = railStock;
    if (stock == null || stock.carOffsets.isEmpty) {
      return _mayReachBody(sweep, engine, type.radius)
          ? _flightEntry(start, end, engine, type.radius)
          : double.infinity;
    }
    // Cars cannot be farther from the engine than their distance along the rail.
    final reach = math.max(
      type.radius,
      stock.carOffsets.last + stock.carRadius,
    );
    if (pursuit == null && !_mayReachBody(sweep, engine, reach)) {
      return double.infinity;
    }
    var entry = _mayReachBody(sweep, engine, type.radius)
        ? _flightEntry(start, end, engine, type.radius)
        : double.infinity;
    for (final center in _railCenters(stock)) {
      if (!_mayReachBody(sweep, center, stock.carRadius)) continue;
      entry = math.min(
        entry,
        _flightEntry(start, end, center, stock.carRadius),
      );
    }
    return entry;
  }

  Offset hitPointFrom(Offset source, {double advance = 0, bool drive = false}) {
    var point = at;
    if (railStock case final stock?) {
      var distance = (point - source).distanceSquared;
      var closest = progress;
      var radius = type.radius;
      final centers = _railCenters(stock);
      for (var i = 0; i < centers.length; i++) {
        final candidate = (centers[i] - source).distanceSquared;
        if (candidate >= distance) continue;
        point = centers[i];
        distance = candidate;
        closest = progress - stock.carOffsets[i];
        radius = stock.carRadius;
      }
      if (drive) {
        final (point, heading) = route.sample(closest + advance);
        return point - Offset.fromDirection(heading, radius * .58);
      }
      if (advance != 0 || pursuit != null) {
        return route._pointAt(closest + advance);
      }
    }
    return drive ? drivePoint : point;
  }

  double get distanceToGate => route.total - progress - (railStock?.nose ?? 0);
  String get fieldNote => rearPursuit
      ? 'Scouts its entry area, can strafe a nearby gun, then hunts the rear coach.'
      : type.fieldNote;
}

class Tower {
  Tower(this.pad, this.kind, {Offset? position, this.setupRemaining = 0})
    : at = position ?? hardpoints[pad],
      charge = kind == Gun.phalanx ? 1 : 0;
  final int pad;
  final Gun kind;
  double charge;
  double setupRemaining;
  double recoveryRemaining = 0;
  double _refitRemaining = 0;
  double get refitRemaining => _refitRemaining;
  bool get refitting => _refitRemaining > 0;
  Bogey? lock;
  double lockFor = 0;
  bool get assembling => setupRemaining > 0;
  bool get recovering => recoveryRemaining > 0;
  static const maxHull = 90;
  int hull = maxHull;
  double aim = 0;
  double swivelSpeed = 0;
  Bogey? tracking;
  double kick = 0;
  double _phalanxCooldown = 0;
  int _phalanxRoundsLeft = Gun.phalanxMagazine;
  double _phalanxReloadRemaining = 0;
  bool _phalanxFiring = false;
  double _phalanxRotation = 0;

  bool get phalanxFiring => _phalanxFiring;
  double get phalanxRotation => _phalanxRotation;
  bool jammed = false;
  final Offset at;
  double get maxSwivelSpeed => switch (kind) {
    Gun.repeater => 8.0,
    Gun.lance => 5.8,
    Gun.mortar => 5.1,
    Gun.arc => 7.0,
    Gun.flechette => 9.2,
    Gun.tether => 6.4,
    Gun.rocket => 4.8,
    Gun.phalanx => 7.0,
  };

  double slewToward(double? bearing, double dt) {
    final difference = bearing == null ? 0.0 : _shortAngle(bearing - aim);
    final limit = maxSwivelSpeed;
    final desiredSpeed = (difference * 13).clamp(-limit, limit);
    // Accelerate the mount under load and ease into the target as it settles.
    final acceleration = limit * 5.5 * dt;
    swivelSpeed += (desiredSpeed - swivelSpeed).clamp(
      -acceleration,
      acceleration,
    );
    var turn = swivelSpeed * dt;
    if (bearing != null &&
        dt > 0 &&
        turn * difference >= 0 &&
        turn.abs() >= difference.abs()) {
      turn = difference;
      swivelSpeed = turn / dt;
    }
    aim = _shortAngle(aim + turn);
    return bearing == null ? 0 : _shortAngle(bearing - aim).abs();
  }

  static double _shortAngle(double radians) =>
      math.atan2(math.sin(radians), math.cos(radians));

  static const maxLevel = 4;
  static const _refitDurations = [10.0, 15.0, 20.0];
  int level = 1;
  int invested = 0;
  int? get upgradeCost => switch (level) {
    _ when refitting => null,
    1 => (kind.cost * .8).ceil(),
    2 => (kind.cost * 1.2).ceil(),
    3 => (kind.cost * 1.5).ceil(),
    _ => null,
  };
  double get range => kind.range * (1 + .08 * _refitSteps(level));
  int get tetherCapacity => math.min(level, 3);
  double get damageScale {
    final mark = math.min(level, 3);
    final scale = switch (kind) {
      Gun.lance when mark == 3 => 1.45,
      Gun.flechette || Gun.rocket => 1 + .18 * (mark - 1),
      Gun.tether => 1 + .15 * (mark - 1),
      _ => 1 + .25 * (mark - 1),
    };
    return level == 4 ? scale * 1.08 : scale;
  }

  int get resale => ((kind.cost + invested) * .70 * hull / maxHull).floor();
}

class Round {
  Round(
    this.origin,
    this.target,
    this.gun,
    this.order,
    this.duration, {
    Offset? landing,
    this.damageScale = 1,
    this.bearing,
    this.mark = 1,
    this.mount,
    this.dartHits,
    this.muzzleOffset = 0,
    this.launchHeading = 0,
    this.roofMounted = false,
  }) : endpoint = landing ?? target.at,
       point = origin,
       course = bearing ?? (target.at - origin).direction,
       guidance = landing ?? target.at;
  final Offset origin;
  final Bogey target;
  final Gun gun;
  final Order order;
  final double duration, damageScale;
  final Offset endpoint;
  final double? bearing;
  final int mark;
  final Tower? mount;
  final Map<Bogey, int>? dartHits;
  final double muzzleOffset, launchHeading;
  final bool roofMounted;
  Offset point, guidance;
  double course;
  double time = 0;
  double get fraction => (time / duration).clamp(0, 1);
}

class IncendiaryPatch {
  IncendiaryPatch(this.at, this.gun, this.radius, this.remaining, this.damage);
  final Offset at;
  final Gun gun;
  final double radius, damage;
  double remaining;
}

class Signal {
  Signal(
    this.cue,
    this.at, {
    this.heavy = false,
    this.value = 0,
    this.from,
    this.gun,
    this.contact,
    this.heading = 0,
    this.mark = 1,
    this.coachIndex,
  });
  final Cue cue;
  final Offset at;
  final Offset? from;
  final bool heavy;
  final Gun? gun;
  final Contact? contact;
  final double heading;
  final int mark;
  final int? coachIndex;
  final int value;
  double age = 0;
  double get life => switch (cue) {
    Cue.kill || Cue.breach || Cue.trainHit || Cue.gunHit => .85,
    Cue.disable => 1.15,
    Cue.mortarImpact || Cue.rocketImpact => .68,
    Cue.arcLink => .32,
    Cue.tetherLatch || Cue.screenHit || Cue.repairLink || Cue.ramSurge => .45,
    Cue.rearStrafe => .13,
    Cue.railFire => .40,
    Cue.railCrash => .85,
    Cue.hit => heavy ? .40 : .17,
    Cue.build || Cue.upgrade || Cue.recover || Cue.supplies => .60,
    _ => .28,
  };
}

class Operation {
  Operation({
    Mission? mission,
    int hull = maxTrainHull,
    int supplies = 120,
    this.campaignLeg = 0,
  }) : mission = mission ?? saltland,
       trainHull = hull,
       salvage = supplies {
    _backup = this.mission.usesSectorRaids
        ? double.infinity
        : this.mission.waves.last.at + 57;
  }

  final Mission mission;
  final int campaignLeg;

  double _contactHull(Contact type, int stage) {
    // Preserve the opening stats, then put more of the added hull in the late
    // campaign and in the closing raids of each leg.
    final leg = mission.campaignThreat ?? (campaignLeg / 8).clamp(0.0, 1.0);
    final raid = (stage / math.max(1, mission.waves.length - 1)).clamp(
      0.0,
      1.0,
    );
    final journey = leg * (.55 + .45 * leg);
    final encounter = raid * (.55 + .45 * raid);
    final (journeyGain, encounterGain) = switch (type) {
      Contact.scout || Contact.interceptor => (.36, .22),
      Contact.jammer || Contact.ward || Contact.tender => (.30, .24),
      Contact.demolition || Contact.ram => (.35, .25),
      Contact.armor => (.40, .29),
      Contact.railRam || Contact.railPursuit => (.28, .20),
      Contact.railBattery => (.31, .22),
      Contact.railBreaker => (.34, .25),
    };
    return (type.hp * (1 + journeyGain * journey + encounterGain * encounter))
        .roundToDouble();
  }

  bool bypass = false;
  RailPath get track =>
      bypass ? mission.bypass ?? mission.track : mission.track;
  bool get switchCommitted => distance >= mission.switchDistance;
  bool get canSwitch =>
      mission.bypass != null && !terminal && !paused && !switchCommitted;
  String get routeName =>
      bypass ? mission.routeLabels.$2 : mission.routeLabels.$1;
  String get alternateRouteName =>
      bypass ? mission.routeLabels.$1 : mission.routeLabels.$2;

  void throwSwitch() {
    if (!canSwitch) return;
    bypass = !bypass;
    _notify('$routeName set', Cue.routeSwitch, mission.switchPoint!);
  }

  Phase phase = Phase.staging;
  Power power = Power.drive;
  Order railOrder = Order.hull;
  bool paused = false;
  int salvage;
  int integrity = maxGate;
  int trainHull;
  double trainHitFor = 0;
  final trainDefense = TrainDefense();
  int get pursuing => contacts
      .where(
        (enemy) =>
            enemy.alive &&
            (enemy.rearPursuit
                ? huntsTrain(enemy)
                : enemy.pursuit != null || enemy.onRails && huntsTrain(enemy)),
      )
      .length;
  static const coachOffsets = [25.5, 49.5];
  (Offset, double) _trainPose(double at) => at <= track.total
      ? track.sample(at)
      : mission.berth.sample(at - track.total);
  (Offset, double) coachPose(int index) =>
      _trainPose(distance - coachOffsets[index]);
  Offset? get visibleTrainMarker {
    if (docked) return null;
    if (distance < track.total) return train.$1;
    for (final (index, offset) in coachOffsets.indexed) {
      if (distance - offset < track.total) return coachPose(index).$1;
    }
    return null;
  }

  Offset get trainTarget => coachPose(0).$1;
  Offset pursuitTarget(Bogey unit) => docked
      ? mission.exit
      : unit.rearPursuit || unit.onRails
      ? coachPose(1).$1
      : trainTarget;

  double elapsed = 0;
  double _nextInterceptorLock = 0;
  double distance = 0;
  double speed = 0;
  int destroyed = 0;
  int drivesDisabled = 0;
  double weaponsTime = 0;
  double _lastFlood = -floodCooldown;
  bool relayOnline = false;
  bool loadedSupplies = false;
  double loadingRemaining = 0;
  (int, double)? _loadingRaid;
  RaidEntrance? get loadingEntrance {
    final raid = _loadingRaid;
    return raid == null ? null : mission.raidEntrances[raid.$1][Lane.lower];
  }

  double? get loadingOpensIn =>
      _loadingRaid == null ? null : math.max(0, _loadingRaid!.$2 - elapsed);
  double? _transferUntil;
  double get transferRemaining =>
      math.max(0, (_transferUntil ?? elapsed) - elapsed);
  double _currentRaidLead = 0;

  String? get facilityLabel => switch (mission.facility) {
    Facility.load => loadedSupplies ? 'Supplies loaded' : 'Load supplies',
    Facility.scan ||
    Facility.requiredScan => relayOnline ? 'Relay online' : 'Power relay',
    Facility.flood => 'Open floodgate',
    null => mission.sluice == null ? null : 'Open floodgate',
  };

  bool get canUseFacility {
    if (mission.facility == null || mission.facility == Facility.flood) {
      return canFlood;
    }
    if (phase != Phase.running || paused) return false;
    final point = mission.facilityPoint!;
    final canPowerFromBerth =
        docked && mission.facility == Facility.requiredScan;
    if (!canPowerFromBerth && (point - train.$1).distanceSquared > 245 * 245) {
      return false;
    }
    return mission.facility == Facility.load
        ? !loadedSupplies && loadingRemaining == 0
        : !relayOnline && weaponsOnline;
  }

  void useFacility() {
    if (!canUseFacility) return;
    if (mission.facility == null || mission.facility == Facility.flood) {
      releaseFlood();
      return;
    }
    final point = mission.facilityPoint!;
    if (mission.facility == Facility.load) {
      loadingRemaining = 12;
      final stage = math.max(
        0,
        math.min(_waveCursor - 1, mission.waves.length - 1),
      );
      final source = mission.raidEntrances[stage][Lane.lower]!;
      _loadingRaid = (stage, elapsed + 5);
      _notify('Loading · rear pursuit in 5s', Cue.wave, source.at);
      if (speed > .7) _emit(Cue.railBrake, train.$1);
    } else {
      relayOnline = true;
      _notify('Relay online', Cue.relayOnline, point);
    }
  }

  double get floodRemaining =>
      math.max(0, _lastFlood + floodDuration - elapsed);
  double get floodRecharge => math.max(0, _lastFlood + floodCooldown - elapsed);
  bool get canFlood =>
      mission.sluice != null &&
      phase == Phase.running &&
      !paused &&
      weaponsOnline &&
      floodRecharge == 0;
  bool insideSpillway(Bogey unit) =>
      mission.sluice != null &&
      unit.lane == Lane.lower &&
      (mission.usesSectorRaids
          ? (unit.at - mission.sluice!).distanceSquared <=
                floodworksRadius * floodworksRadius
          : unit.progress >= mission.floodStart &&
                unit.progress <= mission.floodEnd);
  bool isFlooded(Bogey unit) => floodRemaining > 0 && insideSpillway(unit);
  bool isJamming(Bogey unit) =>
      unit.alive &&
      unit.type == Contact.jammer &&
      !unit.disabled &&
      unit.suppressed <= 0 &&
      !isFlooded(unit);
  int get spillwayContacts => contacts.where(insideSpillway).length;

  void releaseFlood() {
    if (!canFlood) return;
    _lastFlood = elapsed;
    _notify(
      'Spillway flooding · jammers suppressed',
      Cue.flood,
      mission.sluice!,
    );
  }

  int breached = 0;
  int _waveCursor = 0;
  int _supplyStops = 0;
  int _inWave = 0;
  final _rearArrivals = <RearArrival>[];
  final _lastRoadUse = <RaidEntrance, int>{};
  RoadReinforcement? _roadReinforcement;
  RoadReinforcement? get roadReinforcement => _roadReinforcement;
  final _railArrivals = <RailArrival>[];
  double _nextRailDeparture = 0;
  final _railWrecks = <RailWreck>[];
  Iterable<RailArrival> get railArrivals => _railArrivals;
  Iterable<RailWreck> get railWrecks => _railWrecks;
  Iterable<RearArrival> get rearArrivals =>
      _rearArrivals.where((arrival) => arrival.remaining > 0);
  RaidEntrance? reserveEntrance;
  double? _raidStarted;
  static const raidWarning = 4.0;
  static const demolitionWindup = 2.2;
  static const reserveDelay = 34.0;
  static const reserveWarning = 6.0;
  static const recoveryDuration = 3.0;
  static const floodworksRadius = 340.0;
  static const lanceLockDuration = 1.05;
  double? _clearSince;
  final _reservesSent = <int>{};
  double? _reserveDue;

  double? get reserveOpensIn =>
      _reserveDue == null ? null : math.max(0, _reserveDue! - elapsed);

  double get driveLimit =>
      mission.usesSectorRaids ? mission.velocity : driveSpeed;
  double get coastLimit => mission.usesSectorRaids ? mission.coast : coastSpeed;
  int? get raidIndex => _waveCursor < mission.waves.length ? _waveCursor : null;
  double? get raidOpensIn => _raidStarted == null || !mission.usesSectorRaids
      ? null
      : math.max(0, _raidStarted! + _currentRaidLead - elapsed);
  Offset? get nextRaidMarker {
    final index = raidIndex;
    if (index == null || !mission.usesSectorRaids || _raidStarted != null) {
      return null;
    }
    return track.sample(mission.waves[index].at).$1;
  }

  double? get distanceToRaid => nextRaidMarker == null
      ? null
      : math.max(0, mission.waves[raidIndex!].at - distance);
  bool huntsTrain(Bogey unit) =>
      !docked &&
      (unit.rearPursuit
          ? !unit.scouting && unit.demolitionTarget == null
          : unit.type == Contact.interceptor ||
                unit.onRails &&
                    !unit.railCutoff &&
                    (_railTrainCenter(unit.route) ?? double.negativeInfinity) >=
                        unit.progress);
  ({Bogey contact, double seconds})? get imminentBreach {
    if (phase != Phase.running) return null;
    ({Bogey contact, double seconds})? closest;
    var limit = 6.0;
    for (final contact in contacts) {
      if (!contact.alive || contact.demolitionTarget != null) continue;
      if (contact.onRails && !contact.railCutoff && !docked) continue;
      if (!docked &&
          !contact.onRails &&
          (huntsTrain(contact) || contact.pursuit != null)) {
        continue;
      }
      final pace =
          contact.type.speed *
          contact.driveFactor *
          (!contact.onRails && isFlooded(contact) ? .29 : 1);
      final remaining = contact.pursuit == null
          ? contact.distanceToGate
          : (mission.exit - contact.at).distance - 15;
      final seconds = math.max(0.0, remaining) / pace;
      if (seconds > limit) continue;
      closest = (contact: contact, seconds: seconds);
      limit = seconds;
    }
    return closest;
  }

  int wave = 0;
  int _id = 0;
  late double _backup;
  final towers = <int, Tower>{};
  final contacts = <Bogey>[];
  final _airborneContacts = <Bogey>[];
  final rounds = <Round>[];
  final effects = <Signal>[];
  final incendiaryPatches = <IncendiaryPatch>[];
  double _burnClock = 0;
  final audioEvents = <Signal>[];
  Bogey? priority;
  String? notice;
  double noticeFor = 0;

  bool get terminal => phase == Phase.won || phase == Phase.lost;
  double get berthEnd => track.total + mission.berth.total;
  bool get berthing => distance >= track.total && !docked;
  bool get docked => distance >= berthEnd;
  bool get weaponsOnline => docked || power == Power.guns;
  double get trainProgress => (distance / track.total).clamp(0.0, 1.0);
  int get alive => contacts.length;
  double? get nextWave =>
      _waveCursor < mission.waves.length ? mission.waves[_waveCursor].at : null;
  String get waveName => wave == 0 ? 'STANDBY' : mission.waves[wave - 1].name;
  (Offset, double) get train => _trainPose(distance);
  double get eta => (track.total - distance) / driveLimit;

  void dispatch() {
    if (phase != Phase.staging) return;
    phase = Phase.running;
    _notify('Dispatch confirmed', Cue.dispatch, train.$1);
    if (hullCondition(trainHull) == HullCondition.critical) {
      _emit(Cue.trainCritical, train.$1);
    }
  }

  bool place(int pad, Gun gun) {
    if (terminal ||
        paused ||
        pad < 0 ||
        pad >= mission.pads.length ||
        towers.containsKey(pad)) {
      return false;
    }
    if (salvage < gun.cost) {
      _notify(
        'Need ${gun.cost - salvage} more salvage',
        Cue.rejected,
        mission.pads[pad],
      );
      return false;
    }
    final setup = mission.usesSectorRaids && phase == Phase.running
        ? switch (gun) {
            Gun.repeater || Gun.flechette => 2.0,
            Gun.mortar || Gun.arc || Gun.tether => 3.0,
            Gun.lance => 5.0,
            Gun.rocket => 6.0,
            Gun.phalanx => 3.0,
          }
        : 0.0;
    towers[pad] = Tower(
      pad,
      gun,
      position: mission.pads[pad],
      setupRemaining: setup,
    );
    salvage -= gun.cost;
    _emit(Cue.build, mission.pads[pad]);
    return true;
  }

  bool upgrade(int pad) {
    if (terminal || paused) return false;
    final tower = towers[pad];
    final cost = tower?.upgradeCost;
    if (tower == null || cost == null || tower.assembling || tower.recovering) {
      return false;
    }
    if (salvage < cost) {
      _notify('Need ${cost - salvage} more salvage', Cue.rejected, tower.at);
      return false;
    }
    salvage -= cost;
    tower.invested += cost;
    tower._refitRemaining = Tower._refitDurations[tower.level - 1];
    tower.tracking = null;
    tower.lock = null;
    tower.lockFor = 0;
    tower._phalanxFiring = false;
    tower._phalanxCooldown = 0;
    tower._phalanxRoundsLeft = Gun.phalanxMagazine;
    tower._phalanxReloadRemaining = 0;
    if (tower.kind == Gun.phalanx) tower.charge = 1;
    tower.kick = 0;
    _notify(
      phase == Phase.staging
          ? 'Mk ${tower.level + 1} refit queued for dispatch'
          : 'Refitting ${tower.kind.label} to Mk ${tower.level + 1}',
      null,
      tower.at,
    );
    return true;
  }

  void recover(int pad) {
    if (terminal || paused) return;
    final tower = towers[pad];
    if (tower == null || tower.recovering || tower.assembling) return;
    tower._refitRemaining = 0;
    if (mission.usesSectorRaids && phase == Phase.running) {
      tower.recoveryRemaining = recoveryDuration;
      tower.lock = null;
      tower.lockFor = 0;
      tower.tracking = null;
      tower.swivelSpeed = 0;
      tower._phalanxFiring = false;
      return;
    }
    _completeRecovery(tower);
  }

  void _completeRecovery(Tower tower) {
    towers.remove(tower.pad);
    salvage += tower.resale;
    _notify('Recovered ${tower.resale} salvage', Cue.recover, tower.at);
  }

  void transfer(Power mode) {
    if (terminal || paused || docked || power == mode) return;
    power = mode;
    _notify(
      mode == Power.guns
          ? 'Weapons bus live · train coasting'
          : 'Traction restored',
      mode == Power.guns && speed > coastLimit + .5
          ? Cue.railBrake
          : mode == Power.guns
          ? Cue.switchPower
          : Cue.drivePower,
      train.$1,
    );
  }

  void designate(Bogey? enemy) {
    if (terminal) return;
    priority = identical(priority, enemy) ? null : enemy;
  }

  void tick(double dt) {
    if (paused) return;
    if (noticeFor > 0) noticeFor = math.max(0, noticeFor - dt);
    for (final signal in effects) {
      signal.age += dt;
    }
    effects.removeWhere((signal) => signal.age >= signal.life);
    if (phase != Phase.running) return;
    elapsed += dt;
    trainHitFor = math.max(0, trainHitFor - dt);
    final loading = loadingRemaining > 0;
    if (loading) {
      loadingRemaining = math.max(0, loadingRemaining - dt);
      if (loadingRemaining == 0) {
        loadedSupplies = true;
        salvage += 75;
        _notify('Supplies loaded +75', Cue.supplies, mission.facilityPoint!);
      }
    }
    if (!docked) {
      final target = loading
          ? 0.0
          : (berthing
                    ? 14.0
                    : power == Power.drive
                    ? driveLimit
                    : coastLimit) *
                (trainHitFor > 0 ? .66 : 1);
      final response = power == Power.drive ? 2.9 : 1.8;
      speed += (target - speed).clamp(-response * dt, response * dt);
      if (power == Power.guns) weaponsTime += dt;
      final candidate = math.min(berthEnd, distance + speed * dt);
      final limit = _trainTrafficLimit();
      if (candidate > limit) speed = 0;
      distance = math.max(distance, math.min(candidate, limit));
      if (docked) {
        speed = 0;
        _transferUntil = elapsed + mission.transferTime;
        _notify('Train docked · full weapons power', Cue.railStop, train.$1);
      }
    }
    while (_supplyStops < mission.supplyStops.length &&
        distance >= mission.supplyStops[_supplyStops]) {
      _supplyStops++;
      final payout = _supplyStops == mission.supplyStops.length
          ? mission.supplyValue - mission.openingRaidSalvage
          : mission.supplyValue;
      salvage += payout;
      _notify('District supplies secured  +$payout', Cue.supplies, train.$1);
    }
    _arrivals();
    if (_loadingRaid case (final stage, final opening)?
        when elapsed >= opening) {
      contacts.add(
        _contact(
          Lane.lower,
          Contact.interceptor,
          stage: stage,
          paysSalvage: false,
        ),
      );
      _loadingRaid = null;
    }
    _releaseRoadReinforcement();
    _pursuitReserve();
    _releaseRailArrivals();
    _advanceContacts(dt);
    _advanceRailTraffic(dt);
    if (integrity <= 0 || trainHull <= 0) {
      phase = Phase.lost;
      incendiaryPatches.clear();
      _emit(Cue.defeat, trainHull == 0 ? train.$1 : mission.exit);
      return;
    }
    _updateIncendiary(dt);
    _hitRounds(dt);
    _updateTrainDefense(dt);
    List<Tower>? recovered;
    for (final tower in towers.values) {
      if (tower.recovering) {
        tower.recoveryRemaining = math.max(0, tower.recoveryRemaining - dt);
        if (!tower.recovering) (recovered ??= []).add(tower);
      } else {
        _tower(tower, dt);
      }
    }
    if (recovered != null) {
      for (final tower in recovered) {
        _completeRecovery(tower);
      }
    }
    contacts.removeWhere((enemy) => !enemy.alive);
    if (priority?.alive == false) priority = null;
    if (docked &&
        transferRemaining == 0 &&
        (mission.facility != Facility.requiredScan || relayOnline) &&
        _waveCursor == mission.waves.length &&
        _roadReinforcement == null &&
        _railArrivals.isEmpty &&
        contacts.isEmpty) {
      phase = Phase.won;
      incendiaryPatches.clear();
      _emit(
        mission.id == 'aster-station' ? Cue.delivery : Cue.dock,
        mission.exit,
      );
    }
  }

  void _arrivals() {
    while (_waveCursor < mission.waves.length) {
      final entry = mission.waves[_waveCursor];
      final scheduled = entry.contactsOn(bypass: bypass);
      final sector = mission.usesSectorRaids;
      if (_raidStarted == null) {
        if ((sector ? distance : elapsed) < entry.at) break;
        _raidStarted = sector ? elapsed : entry.at;
        _currentRaidLead = sector ? mission.warning + (relayOnline ? 4 : 0) : 0;
        _clearSince = null;
        _reserveDue = null;
        reserveEntrance = null;
        for (final column in entry.rear) {
          _rearArrivals.add(
            RearArrival(
              _rearAccess(column.lane, along: column.alongClearedRail),
              _raidStarted! + _currentRaidLead + column.delay,
              column.count,
            ),
          );
        }
        wave = _waveCursor + 1;
        _notify(
          sector
              ? 'Raid forming · ${entry.name.toLowerCase()}'
              : 'Wave $wave · ${entry.name.toLowerCase()}',
          Cue.wave,
          scheduled.isEmpty
              ? mission.exit
              : mission.raidEntrances[_waveCursor][scheduled.first.$2]!.at,
        );
        _scheduleRailColumns(entry.rail, _waveCursor);
        _scheduleRoadReinforcement();
      }
      final activeFor = elapsed - _raidStarted! - _currentRaidLead;
      for (final arrival in rearArrivals) {
        while (arrival.remaining > 0 && arrival.opensIn(elapsed) == 0) {
          final first = arrival._released == 0;
          contacts.add(
            _rearContact(
              arrival.entrance,
              arrival._released,
              stage: _waveCursor,
              paysSalvage: first,
            ),
          );
          if (first) {
            _notify(
              'Rear scouts inbound · cover the rear',
              Cue.intercept,
              arrival.entrance.at,
            );
          }
          arrival._released++;
        }
      }
      while (_inWave < scheduled.length) {
        final (delay, lane, type) = scheduled[_inWave];
        if (activeFor < delay) break;
        final entrance = mission.raidEntrances[_waveCursor][lane]!;
        _lastRoadUse[entrance] = _waveCursor;
        final openingSalvage = _waveCursor == 0
            ? mission.openingRaidSalvage
            : 0;
        // Split the transferred budget across the authored opening contacts.
        final bonus =
            openingSalvage ~/ scheduled.length +
            (_inWave < openingSalvage % scheduled.length ? 1 : 0);
        contacts.add(
          _contactAt(entrance, type, stage: _waveCursor, salvageBonus: bonus),
        );
        _inWave++;
      }
      if (_inWave < scheduled.length || rearArrivals.isNotEmpty) {
        break;
      }
      _inWave = 0;
      _rearArrivals.clear();
      _raidStarted = null;
      _waveCursor++;
    }
    if (!docked && _waveCursor == mission.waves.length && elapsed >= _backup) {
      final lane = (_backup ~/ 20).isEven ? Lane.lower : Lane.upper;
      _backup += 17;
      contacts
        ..add(_contact(lane, Contact.armor, stage: mission.waves.length - 1))
        ..add(
          _contact(
            Lane.values[1 - lane.index],
            Contact.jammer,
            stage: mission.waves.length - 1,
          ),
        );
      _notify(
        'Pursuit reserves inbound · keep the train moving',
        Cue.wave,
        mission.exit,
      );
    }
  }

  void _scheduleRoadReinforcement() {
    if (!mission.usesSectorRaids ||
        docked ||
        _waveCursor < 2 ||
        _roadReinforcement != null) {
      return;
    }
    final forwardEntrances = mission.raidEntrances[_waveCursor].values;
    final preferredLane = _waveCursor.isEven ? Lane.upper : Lane.lower;
    RaidEntrance? chosen;
    var mostRecent = -1;
    for (final entry in _lastRoadUse.entries) {
      final source = entry.key;
      final lastUsed = entry.value;
      // Give each entrance a full intervening raid and leave the current
      // forward entrances to the authored wave.
      if (lastUsed >= _waveCursor - 1 || forwardEntrances.contains(source)) {
        continue;
      }
      if (lastUsed > mostRecent ||
          (lastUsed == mostRecent && source.lane == preferredLane)) {
        chosen = source;
        mostRecent = lastUsed;
      }
    }
    if (chosen == null) return;
    _roadReinforcement = RoadReinforcement(
      chosen,
      elapsed + _currentRaidLead + 5,
      _waveCursor,
    );
  }

  void _releaseRoadReinforcement() {
    final arrival = _roadReinforcement;
    if (arrival == null) return;
    while (arrival.remaining > 0 && arrival.opensIn(elapsed) == 0) {
      if (arrival._released == 0) {
        _lastRoadUse[arrival.entrance] = arrival._stage;
        _notify('Road reinforcements entering', Cue.wave, arrival.entrance.at);
      }
      final type = RoadReinforcement._contacts[arrival._released++];
      contacts.add(_contactAt(arrival.entrance, type, stage: arrival._stage));
    }
    if (arrival.remaining == 0) _roadReinforcement = null;
  }

  void _pursuitReserve() {
    if (!mission.usesSectorRaids ||
        docked ||
        _raidStarted != null ||
        _roadReinforcement != null ||
        _waveCursor < 2 ||
        _reservesSent.contains(_waveCursor)) {
      _clearSince = null;
      _reserveDue = null;
      reserveEntrance = null;
      return;
    }
    if (reserveEntrance case final source?) {
      if (elapsed < _reserveDue!) return;
      final stage = _waveCursor - 1;
      // The reserve launches together, with room between the two airframes.
      contacts
        ..add(_rearContact(source, 0, stage: stage))
        ..add(_rearContact(source, 1, stage: stage, entryOffset: 40));
      _reservesSent.add(_waveCursor);
      _reserveDue = null;
      reserveEntrance = null;
      _notify(
        'Pursuit reserve entering · keep moving',
        Cue.intercept,
        source.at,
      );
      return;
    }
    if (contacts.isNotEmpty || _railArrivals.isNotEmpty) {
      _clearSince = null;
      return;
    }
    final quietStart = _clearSince ??= elapsed;
    if (elapsed - quietStart >= reserveDelay) {
      final lane = _waveCursor.isEven ? Lane.upper : Lane.lower;
      reserveEntrance = _rearAccess(lane);
      _reserveDue = elapsed + reserveWarning;
      _notify(
        'Pursuit reserve marked behind the train',
        Cue.wave,
        reserveEntrance!.at,
      );
    }
  }

  RaidEntrance _rearAccess(Lane lane, {double along = 1}) {
    final trail = math.max(0.0, distance - coachOffsets.last - 95);
    // Keep distant columns near their assigned part of the route, even when
    // a hardpoint closer to the last wagon would also make a good approach.
    final opening = math.min(165.0, trail);
    final railDistance = opening + (trail - opening) * along;
    final (merge, heading) = track.sample(railDistance);
    final forward = Offset.fromDirection(heading);
    final outward =
        Offset(-forward.dy, forward.dx) * (lane == Lane.upper ? -1 : 1);
    final edge = mission.chart.deflate(10);
    Offset inside(Offset point) => Offset(
      point.dx.clamp(edge.left, edge.right),
      point.dy.clamp(edge.top, edge.bottom),
    );
    final spur = RailPath([
      inside(merge + outward * 145 - forward * 52),
      inside(merge + outward * 128 + forward * 24),
      inside(merge + outward * 76 + forward * 104),
    ]);
    return RaidEntrance(lane, spur, spur.total, railDistance: railDistance);
  }

  Bogey _rearContact(
    RaidEntrance source,
    int index, {
    required int stage,
    bool paysSalvage = false,
    double entryOffset = 0,
  }) {
    final type = index == 0 ? Contact.interceptor : Contact.scout;
    final (position, heading) = source.path.sample(entryOffset);
    return Bogey(
        _id++,
        source.lane,
        type,
        path: source.path,
        paysSalvage: paysSalvage,
        rearPursuit: true,
        hull: _contactHull(type, stage),
      )
      ..pursuit = position
      ..pursuitHeading = heading;
  }

  Bogey _contact(
    Lane lane,
    Contact type, {
    required int stage,
    bool paysSalvage = true,
  }) => _contactAt(
    mission.raidEntrances[stage][lane]!,
    type,
    stage: stage,
    paysSalvage: paysSalvage,
  );

  Bogey _contactAt(
    RaidEntrance entrance,
    Contact type, {
    required int stage,
    bool paysSalvage = true,
    int salvageBonus = 0,
  }) {
    return Bogey(
      _id++,
      entrance.lane,
      type,
      path: entrance.path,
      interceptAfter: entrance.interceptAfter,
      paysSalvage: paysSalvage,
      salvageBonus: salvageBonus,
      hull: _contactHull(type, stage),
    );
  }

  void _advanceContacts(double dt) {
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      enemy.motionSpeed = 0;
      enemy.flash = math.max(0, enemy.flash - dt);
      enemy.suppressed = math.max(0, enemy.suppressed - dt);
      enemy.driveStagger = math.max(0, enemy.driveStagger - dt);
      enemy.driveRecovery = math.max(0, enemy.driveRecovery - dt);
      enemy.driveStress = math.max(0, enemy.driveStress - dt * .60);
      final owner = enemy.tetherOwner;
      enemy.tetherRemaining =
          enemy.disabled ||
              owner != null &&
                  (!identical(towers[owner.pad], owner) || owner.recovering)
          ? 0
          : math.max(0, enemy.tetherRemaining - dt);
      if (enemy.tetherRemaining == 0) {
        enemy.tetherPost = null;
        enemy.tetherOwner = null;
        enemy.tetherDrive = false;
      }
      if (enemy.onRails) continue;
      if (enemy.type == Contact.tender) _repairAlly(enemy, dt);
      if (enemy.pursuit != null) {
        if (_airborneContacts.isEmpty) {
          for (final unit in contacts) {
            if (unit.alive && unit.pursuit != null) _airborneContacts.add(unit);
          }
        }
        if (enemy.rearPursuit) {
          _flyRearScout(enemy, dt);
        } else {
          _flyInterceptor(enemy, dt);
        }
        continue;
      }
      if (enemy.type == Contact.demolition && _attackGun(enemy, dt)) continue;
      final stride =
          enemy.type.speed *
          enemy.driveFactor *
          (isFlooded(enemy) ? .29 : 1) *
          dt;
      final previousProgress = enemy.progress;
      enemy.progress += stride;
      enemy.motionSpeed = dt > 0 ? stride / dt : 0;
      if (huntsTrain(enemy) &&
          enemy.progress >=
              (enemy.interceptAfter ??
                  enemy.route.lengths[mission.interceptNode])) {
        enemy.pursuit = enemy.at;
        enemy.pursuitHeading = enemy.route.sample(previousProgress).$2;
        _notify(
          'Interceptor broke off · defend the train',
          Cue.intercept,
          enemy.at,
        );
      } else if (enemy.progress >= enemy.route.total) {
        _breachGate(enemy);
      }
    }
    _airborneContacts.clear();
  }

  bool _attackGun(Bogey enemy, double dt) {
    enemy.reload = math.max(0, enemy.reload - dt);
    if (enemy.disabled || enemy.reload > 0) {
      enemy.demolitionTarget = null;
      enemy.windup = 0;
      return false;
    }
    var target = enemy.demolitionTarget;
    if (target != null && !identical(towers[target.pad], target)) {
      target = null;
      enemy.windup = 0;
    }
    if (target == null) {
      var nearest = 124.0 * 124;
      for (final tower in towers.values) {
        final range = (tower.at - enemy.at).distanceSquared;
        if (range >= nearest) continue;
        nearest = range;
        target = tower;
      }
      if (target == null) {
        enemy.demolitionTarget = null;
        return false;
      }
      enemy.demolitionTarget = target;
      _notify('Demolition targeting a gun', Cue.intercept, target.at);
    }
    enemy.windup += dt;
    if (enemy.windup >= demolitionWindup) {
      final destroyed = _hitPad(target, 30, enemy.at);
      enemy.windup = 0;
      enemy.demolitionTarget = null;
      enemy.reload = destroyed ? 1.8 : 0;
    }
    return true;
  }

  bool _hitPad(Tower tower, int damage, Offset source, {bool tracer = true}) {
    tower.hull = math.max(0, tower.hull - damage);
    final destroyed = tower.hull == 0;
    if (destroyed) towers.remove(tower.pad);
    _notify(
      destroyed
          ? 'Gun destroyed'
          : 'Gun hit · ${tower.hull}/${Tower.maxHull} hull',
      null,
      tower.at,
    );
    _emit(
      Cue.gunHit,
      tower.at,
      from: tracer ? source : null,
      heavy: destroyed,
      value: -damage,
    );
    return destroyed;
  }

  void _hitTrain(
    int damage,
    int coach,
    Offset source, {
    double slowFor = .55,
    bool tracer = true,
  }) {
    final wasCritical = hullCondition(trainHull) == HullCondition.critical;
    final lost = math.min(trainHull, damage);
    trainHull -= lost;
    trainHitFor = math.max(trainHitFor, slowFor);
    notice = 'Train hit · $trainHull% hull remaining';
    noticeFor = 2.2;
    _emit(
      Cue.trainHit,
      coachPose(coach).$1,
      from: tracer ? source : null,
      heavy: true,
      value: -lost,
      coachIndex: coach,
    );
    if (!wasCritical &&
        trainHull > 0 &&
        hullCondition(trainHull) == HullCondition.critical) {
      _emit(Cue.trainCritical, coachPose(coach).$1);
    }
  }

  void _breachGate(Bogey enemy) {
    enemy.alive = false;
    final damage = enemy.disabled
        ? (enemy.type.breach * .6).ceil()
        : enemy.type.breach;
    final lost = math.min(integrity, damage);
    if (lost == 0) return;
    integrity -= lost;
    breached++;
    _emit(
      Cue.breach,
      mission.exit,
      heavy: enemy.type.heavyArmor,
      contact: enemy.type,
      value: -lost,
    );
  }

  void _tower(Tower tower, double dt) {
    if (tower.refitting) {
      final remaining = tower._refitRemaining;
      tower._refitRemaining = math.max(0, remaining - dt);
      if (tower.refitRemaining > 1e-8) return;
      tower._refitRemaining = 0;
      tower.level++;
      _notify(
        '${tower.kind.label} upgraded to Mk ${tower.level}',
        Cue.upgrade,
        tower.at,
      );
      dt = math.max(0, dt - remaining);
    }
    final wasAssembling = tower.assembling;
    tower.setupRemaining = math.max(0, tower.setupRemaining - dt);
    if (wasAssembling && !tower.assembling) _emit(Cue.mountReady, tower.at);
    tower.kick = math.max(0, tower.kick - dt);
    final wasJammed = tower.jammed;
    tower.jammed = contacts.any(
      (other) =>
          isJamming(other) && (other.at - tower.at).distanceSquared <= 91 * 91,
    );
    if (tower.jammed && !wasJammed) _emit(Cue.jam, tower.at);
    final gun = tower.kind;
    if (gun == Gun.phalanx) {
      _updatePhalanx(tower, dt);
      return;
    }
    final preferred = priority;
    final tetherReady =
        gun != Gun.tether ||
        contacts
                    .where((unit) => unit.alive && unit.tetherOwner == tower)
                    .length +
                rounds
                    .where((shot) => shot.mount == tower && shot.target.alive)
                    .length <
            tower.tetherCapacity;
    bool eligible(Bogey unit) =>
        unit.alive &&
        _inRange(tower, unit) &&
        (gun != Gun.tether ||
            (!unit.disabled &&
                unit.tetherRemaining == 0 &&
                !rounds.any(
                  (shot) => shot.gun == Gun.tether && shot.target == unit,
                )));
    final target = tower.assembling || !tetherReady
        ? null
        : preferred != null && eligible(preferred)
        ? preferred
        : _findTarget(tower, eligible);
    tower.tracking = target;
    final flight = switch (gun) {
      Gun.lance => .13,
      Gun.mortar => .76,
      Gun.arc => .09,
      Gun.flechette => tower.range / _flechetteSpeed,
      Gun.tether => .33,
      Gun.rocket => 1.65,
      Gun.phalanx => tower.range / _phalanxSpeed,
      Gun.repeater =>
        target == null
            ? .06
            : .06 + (target.hitPointFrom(tower.at) - tower.at).distance / 1100,
    };
    final order =
        gun.supportsDriveAim &&
            railOrder == Order.drive &&
            target?.disabled == false
        ? Order.drive
        : Order.hull;
    var landing = target == null
        ? null
        : _aimPoint(target, gun, flight, tower.at, order);
    if (gun == Gun.mortar && landing != null) {
      final predicted = landing - tower.at;
      if (predicted.distanceSquared < mortarMinimumRange * mortarMinimumRange) {
        final bearing = predicted == Offset.zero
            ? (target!.hitPointFrom(tower.at) - tower.at).direction
            : predicted.direction;
        landing = tower.at + Offset.fromDirection(bearing, mortarMinimumRange);
      }
    }
    final delta = landing == null ? null : landing - tower.at;
    final mismatch = tower.slewToward(
      delta == null ? null : math.atan2(delta.dy, delta.dx),
      dt,
    );

    if (gun.needsWeapons && !weaponsOnline) {
      tower.lock = null;
      tower.lockFor = 0;
      return;
    }
    final cycle = gun.cycle(powered: weaponsOnline, mark: tower.level);
    tower.charge = math.min(
      1,
      tower.charge + dt / cycle * (tower.jammed ? .34 : 1),
    );
    if (target == null || tower.assembling) {
      tower.lock = null;
      tower.lockFor = 0;
      return;
    }
    if (tower.charge < 1) return;
    if (gun == Gun.lance && mission.usesSectorRaids) {
      if (!identical(target, tower.lock)) {
        tower.lock = target;
        tower.lockFor = 0;
      }
      if (mismatch <= .19) tower.lockFor += dt;
      if (tower.lockFor < lanceLockDuration) return;
    }
    if (mismatch > .16) return;
    tower.lock = null;
    tower.lockFor = 0;
    tower.charge = 0;
    tower.kick = gun == Gun.lance || gun == Gun.mortar || gun == Gun.rocket
        ? .27
        : .11;
    final spread =
        (.105 - .012 * _refitSteps(tower.level)) *
        (order == Order.drive ? .76 : 1);
    final dartHits = gun == Gun.flechette && order == Order.drive
        ? <Bogey, int>{}
        : null;
    for (final angle in gun == Gun.flechette ? [-spread, 0.0, spread] : [0.0]) {
      rounds.add(
        Round(
          tower.at,
          target,
          gun,
          order,
          flight,
          mount: gun == Gun.tether ? tower : null,
          dartHits: dartHits,
          launchHeading: tower.aim,
          muzzleOffset: gun == Gun.flechette ? angle.sign * 6.5 : 0,
          landing: landing,
          damageScale: tower.damageScale,
          bearing: tower.aim + angle,
          mark: tower.level,
        ),
      );
    }
    final cue = switch (gun) {
      Gun.repeater => Cue.repeater,
      Gun.lance => Cue.lance,
      Gun.mortar => Cue.mortar,
      Gun.arc => Cue.arc,
      Gun.flechette => Cue.flechette,
      Gun.tether => Cue.tether,
      Gun.rocket => Cue.rocket,
      Gun.phalanx => Cue.phalanx,
    };
    _emit(
      cue,
      tower.at,
      heavy: tower.kick > .2,
      gun: gun,
      heading: tower.aim,
      mark: tower.level,
    );
  }

  Offset _aimPoint(
    Bogey target,
    Gun gun,
    double flight,
    Offset source,
    Order order,
  ) {
    if (order == Order.drive) {
      return target.drivePoint +
          Offset.fromDirection(
            target.pose.$2,
            gun == Gun.flechette ? target.motionSpeed * .11 : 0,
          );
    }
    if (target.onRails) {
      return target.hitPointFrom(
        source,
        advance:
            target.motionSpeed *
            (gun == Gun.mortar
                ? flight
                : gun == Gun.flechette
                ? .11
                : 0),
      );
    }
    if (gun == Gun.flechette) {
      final heading = target.pose.$2;
      return target.at +
          Offset.fromDirection(heading, target.motionSpeed * .11);
    }
    if (gun != Gun.mortar || target.pursuit != null) return target.at;
    return target.route
        .sample(
          target.progress +
              target.type.speed *
                  flight *
                  target.driveFactor *
                  (isFlooded(target) ? .29 : 1),
        )
        .$1;
  }

  bool _inRange(Tower tower, Bogey enemy) {
    final distance = (enemy.hitPointFrom(tower.at) - tower.at).distanceSquared;
    return distance <= tower.range * tower.range &&
        (tower.kind != Gun.mortar ||
            distance >= mortarMinimumRange * mortarMinimumRange);
  }

  Bogey? _findTarget(Tower tower, bool Function(Bogey) eligible) {
    Bogey? target;
    double best = double.infinity;
    for (final enemy in contacts) {
      if (!eligible(enemy)) continue;
      final armorPreference =
          (tower.kind == Gun.lance || tower.kind == Gun.rocket) &&
              enemy.type.heavyArmor
          ? 72
          : 0;
      final threat =
          tower.kind == Gun.arc && (isJamming(enemy) || isScreening(enemy))
          ? -10.0
          : enemy.scouting && enemy.demolitionTarget == null && !docked
          ? 220 + (enemy.at - tower.at).distance
          : enemy.pursuit != null && !docked
          ? 34 + (enemy.at - trainTarget).distance * .68
          : enemy.distanceToGate - armorPreference;
      // Hold a good contact through small changes in target ordering.
      final score = threat - (identical(tower.tracking, enemy) ? 14 : 0);
      if (score < best) {
        target = enemy;
        best = score;
      }
    }
    return target;
  }

  void _hitRounds(double dt) {
    for (final round in rounds) {
      if (round.gun == Gun.flechette ||
          round.gun == Gun.rocket ||
          round.gun == Gun.phalanx) {
        _stepFlight(round, dt);
        continue;
      }
      round.time += dt;
      if (round.time < round.duration) continue;
      final enemy = round.target;
      if (round.gun == Gun.mortar) {
        _blast(round);
      } else if (enemy.alive) {
        switch (round.gun) {
          case Gun.lance:
            final drive = round.order == Order.drive && !enemy.disabled;
            final hullDamage = switch (enemy.type) {
              Contact.scout => 44,
              Contact.interceptor => 50,
              Contact.jammer => 64,
              Contact.armor => 79,
              Contact.demolition => 72,
              Contact.ward => 61,
              Contact.tender => 49,
              Contact.ram => 70,
              Contact.railRam => 60,
              Contact.railPursuit => 82,
              Contact.railBattery => 90,
              Contact.railBreaker => 117,
            };
            _damage(
              enemy,
              (drive ? 37 : hullDamage) * round.damageScale,
              gun: round.gun,
              from: round.origin,
              heavy: true,
              mark: round.mark,
              disableDrive: drive,
            );
          case Gun.repeater:
            _damage(
              enemy,
              (enemy.type.heavyArmor ? 3 : 10) * round.damageScale,
              gun: round.gun,
              from: round.origin,
              mark: round.mark,
              impact: round.order == Order.drive ? enemy.drivePoint : null,
            );
            if (round.order == Order.drive) _pressureDrive(enemy, round.origin);
          case Gun.arc:
            _conduct(round, enemy);
          case Gun.tether:
            _latchTether(round, enemy);
          case Gun.mortar:
          case Gun.flechette:
          case Gun.rocket:
          case Gun.phalanx:
            break;
        }
      }
    }
    rounds.removeWhere((round) => round.time >= round.duration);
  }

  void _blast(Round round) {
    final point = round.endpoint;
    final radius = mortarBlastRadius(round.mark);
    _emit(Cue.mortarImpact, point, heavy: true, mark: round.mark);
    _ignite(round, point);
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      final distance = (enemy.hitPointFrom(point) - point).distance;
      if (distance > radius) continue;
      final falloff = 1 - .75 * distance / radius;
      final damage = switch (enemy.type) {
        Contact.railRam => 34,
        Contact.railPursuit => 27,
        Contact.railBattery => 20,
        Contact.railBreaker => 12,
        Contact.armor => 26,
        _ => 42,
      };
      _damage(
        enemy,
        damage * falloff * round.damageScale,
        gun: Gun.mortar,
        mark: round.mark,
        from: point,
        heavy: true,
      );
    }
  }

  void _ignite(Round round, Offset point) {
    if (round.mark < 3) return;
    final mortar = round.gun == Gun.mortar;
    if (incendiaryPatches.length == 16) incendiaryPatches.removeAt(0);
    incendiaryPatches.add(
      IncendiaryPatch(
        point,
        round.gun,
        mortar ? 51 : 29,
        mortar ? 3 : 2,
        mortar ? 1.8 : 2.6,
      ),
    );
  }

  void _updateIncendiary(double dt) {
    if (incendiaryPatches.isEmpty) {
      _burnClock = 0;
      return;
    }
    for (final patch in incendiaryPatches) {
      patch.remaining -= dt;
    }
    incendiaryPatches.removeWhere((patch) => patch.remaining <= 0);
    _burnClock += dt;
    while (_burnClock >= .25) {
      _burnClock -= .25;
      for (final enemy in contacts) {
        if (!enemy.alive) continue;
        IncendiaryPatch? hottest;
        var damage = 0.0;
        for (final patch in incendiaryPatches) {
          if (!enemy.bodies.any((body) {
            final reach = patch.radius + body.$2;
            return (body.$1 - patch.at).distanceSquared <= reach * reach;
          })) {
            continue;
          }
          final heat =
              patch.damage *
              (patch.gun == Gun.mortar && enemy.type == Contact.railBreaker
                  ? .3
                  : 1);
          if (heat <= damage) continue;
          hottest = patch;
          damage = heat;
        }
        if (hottest != null) {
          _damage(enemy, damage, gun: hottest.gun, from: hottest.at);
        }
      }
    }
  }

  void _conduct(Round round, Bogey primary) {
    final reach = 70 + 8 * _refitSteps(round.mark);
    final nearby = contacts
        .where(
          (enemy) =>
              enemy.alive &&
              enemy != primary &&
              (enemy.at - primary.at).distanceSquared <= reach * reach,
        )
        .toList();
    nearby.sort(
      (a, b) => (a.at - primary.at).distanceSquared.compareTo(
        (b.at - primary.at).distanceSquared,
      ),
    );
    for (final (enemy, origin, damage) in [
      (primary, round.origin, 25.0),
      for (final enemy in nearby.take(2)) (enemy, primary.at, 15.0),
    ]) {
      _emit(
        Cue.arcLink,
        enemy.at,
        from: origin,
        gun: identical(enemy, primary) && round.bearing != null
            ? Gun.arc
            : null,
        heading: round.bearing ?? 0,
        mark: round.mark,
      );
      if (enemy.type == Contact.jammer) {
        enemy.suppressed = 3.6 + .6 * _refitSteps(round.mark);
      }
      if (enemy.type == Contact.ward) {
        enemy.suppressed = 2.4 + .4 * _refitSteps(round.mark);
      }
      _damage(
        enemy,
        damage * round.damageScale * (enemy.type.heavyArmor ? .65 : 1),
        gun: Gun.arc,
        mark: round.mark,
        from: origin,
      );
    }
  }

  void _damage(
    Bogey enemy,
    double amount, {
    bool heavy = false,
    bool disableDrive = false,
    Offset? impact,
    int mark = 1,
    required Gun gun,
    required Offset from,
  }) {
    final screen = _screenFor(enemy, gun);
    enemy.hp = math.max(0, enemy.hp - amount * (screen == null ? 1 : .72));
    if (screen != null) {
      _emit(Cue.screenHit, enemy.at, from: screen.at);
    }
    enemy.flash = heavy ? .24 : .105;
    if (disableDrive && enemy.hp > 0) {
      enemy.disabled = true;
      enemy.demolitionTarget = null;
      if (enemy.type == Contact.demolition) enemy.windup = 0;
      drivesDisabled++;
      _emit(
        Cue.disable,
        enemy.drivePoint,
        heavy: true,
        from: from,
        heading: enemy.pose.$2,
        mark: mark,
      );
    }
    if (enemy.hp > 0 &&
        enemy.type == Contact.ram &&
        !enemy.surged &&
        enemy.hullFraction <= .5) {
      enemy.surged = true;
      if (!enemy.disabled) _emit(Cue.ramSurge, enemy.at);
    }
    if (enemy.hp == 0) {
      enemy.alive = false;
      if (enemy.onRails) _leaveRailWreck(enemy);
      destroyed++;
      final reward = enemy.paysSalvage
          ? enemy.type.salvage + enemy.salvageBonus
          : 0;
      salvage += reward;
      _emit(
        Cue.kill,
        enemy.at,
        heavy: enemy.type.heavyArmor,
        value: reward,
        gun: gun,
        contact: enemy.type,
        heading: enemy.pose.$2,
        mark: mark,
        from: from,
      );
    } else {
      _emit(
        Cue.hit,
        impact ?? (disableDrive ? enemy.drivePoint : enemy.at),
        heavy: heavy,
        from: from,
        gun: gun,
        mark: mark,
        audible: heavy,
      );
    }
  }

  void _notify(String message, Cue? cue, Offset at) {
    notice = message;
    noticeFor = 2.65;
    if (cue != null) _emit(cue, at);
  }

  void _emit(
    Cue cue,
    Offset at, {
    bool heavy = false,
    int value = 0,
    Offset? from,
    Gun? gun,
    Contact? contact,
    double heading = 0,
    int mark = 1,
    int? coachIndex,
    bool audible = true,
  }) {
    final signal = Signal(
      cue,
      at,
      heavy: heavy,
      value: value,
      from: from,
      gun: gun,
      contact: contact,
      heading: heading,
      mark: mark,
      coachIndex: coachIndex,
    );
    effects.add(signal);
    if (audible) audioEvents.add(signal);
  }
}
