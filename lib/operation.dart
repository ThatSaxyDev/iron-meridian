import 'dart:math' as math;
import 'dart:ui';

part 'campaign_maps.dart';
part 'campaign_expansion.dart';

const gate = Offset(1220, 350);
const field = Rect.fromLTWH(0, 0, 1320, 700);
const passengers = 48;
const sluice = Offset(604, 416);
const floodDuration = 9.0;
const floodCooldown = 34.0;
const maxGate = 100;
const maxTrainHull = 100;
const interceptRange = 83.0;
const prefire = 1.20;
const mortarRadius = 49.0;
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
  repeater('Repeater', 35, 145, 'Fast rounds · clears scouts and sappers'),
  lance(
    'Rail lance',
    55,
    222,
    'Heavy armor and drive damage. Uses Weapons power.',
  ),
  mortar('Mortar', 45, 255, 'Delayed blast. Place where contacts bunch up.'),
  arc(
    'Arc projector',
    40,
    142,
    'Chains to nearby contacts and silences Scramblers.',
  );

  const Gun(this.label, this.cost, this.range, this.description);
  final String label, description;
  bool get needsWeapons => this == lance || this == arc;
  final int cost;
  final double range;
}

enum Order { hull, drive }

enum Cue {
  repeater,
  lance,
  mortar,
  mortarImpact,
  arc,
  arcLink,
  hit,
  disable,
  kill,
  breach,
  switchPower,
  build,
  wave,
  dock,
  jam,
  flood,
  intercept,
  trainHit,
  gunHit,
}

enum Contact {
  scout('Skiff', 29, 52, 11, 9, 8),
  interceptor('Interceptor', 42, 46, 18, 13, 11),
  jammer('Scrambler', 57, 37, 17, 16, 11),
  armor('Bastion', 118, 27, 29, 25, 15),
  demolition('Demolition', 68, 34, 13, 15, 13);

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

  String get fieldNote => switch (this) {
    scout => 'Fast, light terminal attacker.',
    interceptor => 'Breaks off the road to fire on the train.',
    jammer => 'Slows nearby guns. Arc hits briefly shut off jamming.',
    armor => 'Heavy armor. Hits the terminal hardest.',
    demolition =>
      'Stops to destroy nearby guns. Disable its drive to interrupt it.',
  };
}

class RailPath {
  RailPath(this.points, {bool curved = false, int? switchNode})
    : _curved = curved {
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
          108.0,
          math.min(incoming.distance, outgoing.distance) * .29,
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

  Path alignment({double from = 0}) {
    final (start, _) = sample(from);
    final line = Path()..moveTo(start.dx, start.dy);
    for (var i = _segment(from); i < _drawingPoints.length; i++) {
      final point = _drawingPoints[i];
      line.lineTo(point.dx, point.dy);
    }
    return line;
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

  (Offset, double) sample(double distance) {
    final i = _segment(distance);
    final start = _drawingPoints[i - 1];
    final delta = _drawingPoints[i] - start;
    // Negative offsets place coaches on the straight approach to the depot.
    final t =
        (math.min(distance, total) - _distances[i - 1]) /
        (_distances[i] - _distances[i - 1]);
    final at = distance >= total ? points.last : start + delta * t;
    final heading = _curved
        ? Offset.lerp(_tangent(i - 1), _tangent(i), t.clamp(0, 1))!
        : delta;
    return (at, math.atan2(heading.dy, heading.dx));
  }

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
  Offset(515, 353),
  Offset(620, 368),
  Offset(845, 368),
  Offset(980, 350),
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
  Offset(502, 256),
  Offset(516, 436),
  Offset(693, 240),
  Offset(687, 440),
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
    (8.5, Lane.upper, Contact.jammer),
    (10.5, Lane.lower, Contact.scout),
    (12.5, Lane.upper, Contact.scout),
    (15, Lane.lower, Contact.scout),
  ]),
  Wave(62, 'SIGNAL JAM', [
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
  ]),
  Wave(98, 'BREACH GROUP', [
    (0, Lane.upper, Contact.armor),
    (1.4, Lane.lower, Contact.armor),
    (4, Lane.upper, Contact.jammer),
    (5, Lane.lower, Contact.scout),
    (6, Lane.upper, Contact.interceptor),
    (8, Lane.lower, Contact.jammer),
    (10, Lane.upper, Contact.scout),
    (11, Lane.lower, Contact.scout),
    (14, Lane.upper, Contact.armor),
    (16, Lane.lower, Contact.armor),
    (18, Lane.upper, Contact.scout),
    (18.4, Lane.lower, Contact.scout),
  ]),
  Wave(135, 'LAST ASSAULT', [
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
  ]),
];

class Wave {
  const Wave(
    this.at,
    this.name,
    this.contacts, {
    this.rear,
    this.rearCount = 3,
  });
  final double at;
  final String name;
  final (double, Lane)? rear;
  final int rearCount;
  final List<(double, Lane, Contact)> contacts;
}

class Bogey {
  Bogey(
    this.id,
    this.lane,
    this.type, {
    RailPath? path,
    this.interceptAfter,
    this.paysSalvage = true,
    this.rearPursuit = false,
  }) : route = path ?? approaches[lane.index],
       hp = type.hp;
  final int id;
  final Lane lane;
  final Contact type;
  final double? interceptAfter;
  final bool paysSalvage;
  final bool rearPursuit;
  Tower? demolitionTarget;
  double progress = 0;
  double hp;
  double flash = 0;
  double suppressed = 0;
  Offset? pursuit;
  double pursuitHeading = 0;
  double windup = 0;
  double reload = 0;
  bool disabled = false;
  bool alive = true;
  final RailPath route;
  (Offset, double) get pose {
    final point = pursuit;
    return point == null ? route.sample(progress) : (point, pursuitHeading);
  }

  Offset get at => pose.$1;
  double get distanceToGate => route.total - progress;
  String get fieldNote => rearPursuit && type == Contact.scout
      ? 'Light escort. Chases and fires on the last wagon.'
      : type.fieldNote;
}

class Tower {
  Tower(this.pad, this.kind, {Offset? position, this.setupRemaining = 0})
    : at = position ?? hardpoints[pad];
  final int pad;
  final Gun kind;
  double charge = 0;
  double setupRemaining;
  double recoveryRemaining = 0;
  Bogey? lock;
  double lockFor = 0;
  bool get assembling => setupRemaining > 0;
  bool get recovering => recoveryRemaining > 0;
  static const maxHull = 90;
  int hull = maxHull;
  double aim = 0;
  double kick = 0;
  bool jammed = false;
  final Offset at;
  static const maxLevel = 3;
  int level = 1;
  int invested = 0;
  int? get upgradeCost =>
      level == maxLevel ? null : (kind.cost * (level == 1 ? .8 : 1.2)).ceil();
  double get range => kind.range * (1 + .08 * (level - 1));
  double get damageScale =>
      kind == Gun.lance && level == 3 ? 1.45 : 1 + .25 * (level - 1);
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
  }) : endpoint = landing ?? target.at;
  final Offset origin;
  final Bogey target;
  final Gun gun;
  final Order order;
  final double duration, damageScale;
  final Offset endpoint;
  double time = 0;
  double get fraction => (time / duration).clamp(0, 1);
}

class Signal {
  Signal(this.cue, this.at, {this.heavy = false, this.value = 0, this.from});
  final Cue cue;
  final Offset at;
  final Offset? from;
  final bool heavy;
  final int value;
  double age = 0;
  double get life => switch (cue) {
    Cue.kill || Cue.breach || Cue.trainHit || Cue.gunHit => .85,
    Cue.disable => 1.15,
    Cue.mortarImpact => .68,
    Cue.arcLink => .32,
    Cue.hit => .45,
    Cue.build => .60,
    _ => .28,
  };
}

class Operation {
  Operation({Mission? mission, int hull = maxTrainHull, int supplies = 95})
    : mission = mission ?? saltland,
      trainHull = hull,
      salvage = supplies {
    _backup = this.mission.usesSectorRaids
        ? double.infinity
        : this.mission.waves.last.at + 57;
  }

  final Mission mission;
  bool bypass = false;
  RailPath get track =>
      bypass ? mission.bypass ?? mission.track : mission.track;
  bool get switchCommitted => distance >= mission.switchDistance;
  bool get canSwitch =>
      mission.bypass != null && !terminal && !paused && !switchCommitted;
  void throwSwitch() {
    if (!canSwitch) return;
    bypass = !bypass;
    _notify(
      bypass ? 'Bypass set' : 'Direct line set',
      Cue.switchPower,
      mission.switchPoint!,
    );
  }

  Phase phase = Phase.staging;
  Power power = Power.drive;
  Order railOrder = Order.hull;
  bool paused = false;
  int salvage;
  int integrity = maxGate;
  int trainHull;
  double trainHitFor = 0;
  int get pursuing =>
      contacts.where((enemy) => enemy.alive && enemy.pursuit != null).length;
  static const coachOffsets = [25.5, 49.5];
  (Offset, double) coachPose(int index) =>
      track.sample(distance - coachOffsets[index]);
  Offset get trainTarget => coachPose(0).$1;
  Offset pursuitTarget(Bogey unit) => docked
      ? mission.exit
      : unit.rearPursuit
      ? coachPose(1).$1
      : trainTarget;

  double elapsed = 0;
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
    if ((point - train.$1).distanceSquared > 245 * 245) return false;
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
    } else {
      relayOnline = true;
      _notify('Relay online', Cue.switchPower, point);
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
  int _rearReleased = 0;
  RaidEntrance? rearEntrance;
  RaidEntrance? reserveEntrance;
  static const _rearSpacing = .9;
  int get rearRemaining => rearEntrance == null
      ? 0
      : mission.waves[_waveCursor].rearCount - _rearReleased;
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
  double? get rearOpensIn {
    final started = _raidStarted;
    if (started == null || rearEntrance == null) return null;
    return math.max(
      0,
      started +
          _currentRaidLead +
          mission.waves[raidIndex!].rear!.$1 +
          _rearReleased * _rearSpacing -
          elapsed,
    );
  }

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
      (unit.rearPursuit || unit.type == Contact.interceptor) && !docked;
  int wave = 0;
  int _id = 0;
  late double _backup;
  final towers = <int, Tower>{};
  final contacts = <Bogey>[];
  final rounds = <Round>[];
  final effects = <Signal>[];
  final audioEvents = <Signal>[];
  Bogey? priority;
  String? notice;
  double noticeFor = 0;

  bool get terminal => phase == Phase.won || phase == Phase.lost;
  bool get docked => distance >= track.total;
  bool get weaponsOnline => docked || power == Power.guns;
  double get trainProgress => distance / track.total;
  int get alive => contacts.length;
  double? get nextWave =>
      _waveCursor < mission.waves.length ? mission.waves[_waveCursor].at : null;
  String get waveName => wave == 0 ? 'STANDBY' : mission.waves[wave - 1].name;
  (Offset, double) get train => track.sample(distance);
  double get eta => (track.total - distance) / driveLimit;

  void dispatch() {
    if (phase != Phase.staging) return;
    phase = Phase.running;
    _notify('Dispatch confirmed', Cue.switchPower, train.$1);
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
        null,
        mission.pads[pad],
      );
      return false;
    }
    final setup = mission.usesSectorRaids && phase == Phase.running
        ? switch (gun) {
            Gun.repeater => 2.0,
            Gun.mortar || Gun.arc => 3.0,
            Gun.lance => 5.0,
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
      _notify('Need ${cost - salvage} more salvage', null, tower.at);
      return false;
    }
    salvage -= cost;
    tower.invested += cost;
    tower.level++;
    _notify(
      '${tower.kind.label} upgraded to Mk ${tower.level}',
      Cue.build,
      tower.at,
    );
    return true;
  }

  void recover(int pad) {
    if (terminal || paused) return;
    final tower = towers[pad];
    if (tower == null || tower.recovering || tower.assembling) return;
    if (mission.usesSectorRaids && phase == Phase.running) {
      tower.recoveryRemaining = recoveryDuration;
      tower.lock = null;
      tower.lockFor = 0;
      return;
    }
    _completeRecovery(tower);
  }

  void _completeRecovery(Tower tower) {
    towers.remove(tower.pad);
    salvage += tower.resale;
    _notify('Recovered ${tower.resale} salvage', Cue.build, tower.at);
  }

  void transfer(Power mode) {
    if (terminal || paused || docked || power == mode) return;
    power = mode;
    _notify(
      mode == Power.guns
          ? 'Weapons bus live · train coasting'
          : 'Traction restored',
      Cue.switchPower,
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
        _notify('Supplies loaded +75', Cue.build, mission.facilityPoint!);
      }
    }
    if (!docked) {
      final target = loading
          ? 0.0
          : (power == Power.drive ? driveLimit : coastLimit) *
                (trainHitFor > 0 ? .66 : 1);
      final response = power == Power.drive ? 2.9 : 1.8;
      speed += (target - speed).clamp(-response * dt, response * dt);
      if (power == Power.guns) weaponsTime += dt;
      distance = math.min(track.total, distance + speed * dt);
      if (docked) {
        speed = 0;
        _transferUntil = elapsed + mission.transferTime;
        _notify('Train docked · full weapons power', Cue.dock, mission.exit);
      }
    }
    while (_supplyStops < mission.supplyStops.length &&
        distance >= mission.supplyStops[_supplyStops]) {
      _supplyStops++;
      salvage += mission.supplyValue;
      _notify(
        'District supplies secured  +${mission.supplyValue}',
        Cue.build,
        train.$1,
      );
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
    _pursuitReserve();
    _advanceContacts(dt);
    if (integrity <= 0 || trainHull <= 0) {
      phase = Phase.lost;
      return;
    }
    _hitRounds(dt);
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
        contacts.isEmpty) {
      phase = Phase.won;
      _emit(Cue.dock, mission.exit);
    }
  }

  void _arrivals() {
    while (_waveCursor < mission.waves.length) {
      final entry = mission.waves[_waveCursor];
      final sector = mission.usesSectorRaids;
      if (_raidStarted == null) {
        if ((sector ? distance : elapsed) < entry.at) break;
        _raidStarted = sector ? elapsed : entry.at;
        _currentRaidLead = sector ? mission.warning + (relayOnline ? 4 : 0) : 0;
        _clearSince = null;
        _reserveDue = null;
        reserveEntrance = null;
        if (entry.rear case (_, final lane)) {
          rearEntrance = _rearAccess(lane);
        }
        wave = _waveCursor + 1;
        _notify(
          sector
              ? 'Raid forming · ${entry.name.toLowerCase()}'
              : 'Wave $wave · ${entry.name.toLowerCase()}',
          Cue.wave,
          mission.raidEntrances[_waveCursor][entry.contacts.first.$2]!.at,
        );
      }
      final activeFor = elapsed - _raidStarted! - _currentRaidLead;
      if (entry.rear case (final delay, _) when rearEntrance != null) {
        final source = rearEntrance!;
        while (_rearReleased < entry.rearCount &&
            activeFor >= delay + _rearReleased * _rearSpacing) {
          contacts.add(
            _rearContact(
              source,
              _rearReleased,
              paysSalvage: _rearReleased == 0,
            ),
          );
          if (_rearReleased == 0) {
            _notify(
              'Rear column inbound · defend the train',
              Cue.intercept,
              source.at,
            );
          }
          _rearReleased++;
        }
        if (_rearReleased >= entry.rearCount) rearEntrance = null;
      }
      while (_inWave < entry.contacts.length) {
        final (delay, lane, type) = entry.contacts[_inWave];
        if (activeFor < delay) break;
        contacts.add(_contact(lane, type, stage: _waveCursor));
        _inWave++;
      }
      if (_inWave < entry.contacts.length || rearEntrance != null) {
        break;
      }
      _inWave = 0;
      _rearReleased = 0;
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

  void _pursuitReserve() {
    if (!mission.usesSectorRaids ||
        docked ||
        _raidStarted != null ||
        _waveCursor < 2 ||
        _reservesSent.contains(_waveCursor)) {
      _clearSince = null;
      _reserveDue = null;
      reserveEntrance = null;
      return;
    }
    if (reserveEntrance case final source?) {
      if (elapsed < _reserveDue!) return;
      contacts
        ..add(_rearContact(source, 0))
        ..add(_rearContact(source, 1));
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
    if (contacts.isNotEmpty) {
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

  RaidEntrance _rearAccess(Lane lane) {
    // Look along the branch the whole train has already cleared. Favor a
    // feeder near a hardpoint so a rear gun can intercept the column.
    final trail = math.max(0.0, distance - coachOffsets.last - 95);
    final direction = lane == Lane.upper ? -1.0 : 1.0;
    List<Offset>? selected;
    var best = double.infinity;
    for (var delta = 0.0; delta <= trail + 70; delta += 70) {
      final (onTrack, heading) = track.sample(math.max(0, trail - delta));
      final forward = Offset.fromDirection(heading);
      final outward = Offset(-forward.dy, forward.dx) * direction;
      final entrance = onTrack + outward * 135 - forward * 24;
      if (!mission.chart.deflate(10).contains(entrance)) continue;
      final merge = onTrack + outward * 37;
      final nearestPad = mission.pads
          .map((pad) => (merge - pad).distance)
          .reduce(math.min);
      final score = nearestPad + delta * .55;
      if (score >= best) continue;
      best = score;
      selected = [entrance, onTrack + outward * 82, merge];
    }
    if (selected == null) {
      final (at, heading) = track.sample(trail);
      final normal = Offset.fromDirection(heading + math.pi / 2) * -direction;
      selected = [at + normal * 120, at + normal * 70, at + normal * 35];
    }
    final spur = RailPath(selected);
    return RaidEntrance(lane, spur, spur.total);
  }

  Bogey _rearContact(
    RaidEntrance source,
    int index, {
    bool paysSalvage = false,
  }) => Bogey(
    _id++,
    source.lane,
    index == 0 ? Contact.interceptor : Contact.scout,
    path: source.path,
    interceptAfter: source.interceptAfter,
    paysSalvage: paysSalvage,
    rearPursuit: true,
  );

  Bogey _contact(
    Lane lane,
    Contact type, {
    required int stage,
    bool paysSalvage = true,
  }) {
    final entrance = mission.raidEntrances[stage][lane]!;
    return Bogey(
      _id++,
      lane,
      type,
      path: entrance.path,
      interceptAfter: entrance.interceptAfter,
      paysSalvage: paysSalvage,
    );
  }

  void _advanceContacts(double dt) {
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      enemy.flash = math.max(0, enemy.flash - dt);
      enemy.suppressed = math.max(0, enemy.suppressed - dt);
      if (enemy.pursuit != null) {
        _intercept(enemy, dt);
        continue;
      }
      if (enemy.type == Contact.demolition && _attackGun(enemy, dt)) continue;
      final stride =
          enemy.type.speed *
          (enemy.disabled ? .38 : 1) *
          (isFlooded(enemy) ? .29 : 1) *
          dt;
      enemy.progress += stride;
      if ((huntsTrain(enemy) || enemy.rearPursuit) &&
          enemy.progress >=
              (enemy.interceptAfter ??
                  enemy.route.lengths[mission.interceptNode])) {
        enemy.pursuit = enemy.at;
        enemy.pursuitHeading = enemy.route.sample(enemy.progress).$2;
        if (!enemy.rearPursuit) {
          _notify(
            'Interceptor broke off · defend the train',
            Cue.intercept,
            enemy.at,
          );
        }
      } else if (enemy.progress >= enemy.route.total) {
        _breachGate(enemy);
      }
    }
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
      target.hull = math.max(0, target.hull - 30);
      final destroyed = target.hull == 0;
      if (destroyed) towers.remove(target.pad);
      _notify(
        destroyed
            ? 'Gun destroyed'
            : 'Gun hit · ${target.hull}/${Tower.maxHull} hull',
        null,
        target.at,
      );
      _emit(
        Cue.gunHit,
        target.at,
        from: enemy.at,
        heavy: destroyed,
        value: -30,
      );
      enemy.windup = 0;
      enemy.demolitionTarget = null;
      enemy.reload = destroyed ? 1.8 : 0;
    }
    return true;
  }

  void _breachGate(Bogey enemy) {
    enemy.alive = false;
    final damage = enemy.disabled
        ? (enemy.type.breach * .6).ceil()
        : enemy.type.breach;
    integrity = math.max(0, integrity - damage);
    breached++;
    _emit(
      Cue.breach,
      mission.exit,
      heavy: enemy.type == Contact.armor,
      value: -damage,
    );
  }

  void _intercept(Bogey enemy, double dt) {
    final target = pursuitTarget(enemy);
    final attackRange = enemy.rearPursuit ? 155.0 : interceptRange;
    // A hunter following a moving train needs room to finish its windup.
    final openingRange = enemy.rearPursuit && enemy.windup == 0
        ? attackRange * .82
        : attackRange;
    final delta = target - enemy.at;
    final range = delta.distance;
    enemy.reload = math.max(0, enemy.reload - dt);
    if (range > .01) enemy.pursuitHeading = math.atan2(delta.dy, delta.dx);
    if (docked) {
      enemy.windup = 0;
      if (range <= 15) {
        _breachGate(enemy);
        return;
      }
    } else if (range <= openingRange && enemy.reload == 0) {
      enemy.windup += dt;
      if (enemy.windup >= prefire) {
        final rearDamage = enemy.type == Contact.scout ? 3 : 8;
        final damage = enemy.rearPursuit
            ? (enemy.disabled ? (rearDamage / 2).ceil() : rearDamage)
            : (enemy.disabled ? 8 : enemy.type.breach);
        trainHull = math.max(0, trainHull - damage);
        trainHitFor = .55;
        enemy.windup = 0;
        enemy.reload = mission == saltland
            ? (enemy.disabled ? 5.6 : 3.7)
            : enemy.rearPursuit
            ? (enemy.disabled ? 15.0 : 11.0)
            : (enemy.disabled ? 11.0 : 7.0);
        notice = 'Train hit · $trainHull% hull remaining';
        noticeFor = 2.2;
        _emit(
          Cue.trainHit,
          target,
          from: enemy.at,
          heavy: true,
          value: -damage,
        );
      }
      return;
    } else {
      enemy.windup = 0;
    }
    if (range > .01) {
      final pace = enemy.type.speed * (enemy.disabled ? .38 : 1);
      final approachDistance = docked
          ? range
          : math.max(0.0, range - attackRange * .76);
      enemy.pursuit =
          enemy.at + delta / range * math.min(approachDistance, dt * pace);
    }
  }

  void _tower(Tower tower, double dt) {
    tower.setupRemaining = math.max(0, tower.setupRemaining - dt);
    tower.kick = math.max(0, tower.kick - dt);
    final wasJammed = tower.jammed;
    tower.jammed = contacts.any(
      (other) =>
          isJamming(other) && (other.at - tower.at).distanceSquared <= 91 * 91,
    );
    if (tower.jammed && !wasJammed) _emit(Cue.jam, tower.at);
    if (tower.kind.needsWeapons && !weaponsOnline) {
      tower.lock = null;
      tower.lockFor = 0;
      return;
    }
    final cycle = switch (tower.kind) {
      Gun.lance => 2.8,
      Gun.repeater => weaponsOnline ? .44 : .69,
      Gun.mortar => weaponsOnline ? 2.5 : 3.35,
      Gun.arc => 1.65,
    };
    tower.charge = math.min(
      1,
      tower.charge + dt / cycle * (tower.jammed ? .34 : 1),
    );
    if (tower.charge < 1 || tower.assembling) return;

    final preferred = priority;
    final target =
        preferred != null && preferred.alive && _inRange(tower, preferred)
        ? preferred
        : _findTarget(tower);
    if (target == null) {
      tower.lock = null;
      tower.lockFor = 0;
      return;
    }
    final gun = tower.kind;
    if (gun == Gun.lance && mission.usesSectorRaids) {
      if (!identical(target, tower.lock)) {
        tower.lock = target;
        tower.lockFor = 0;
      }
      final delta = target.at - tower.at;
      tower.aim = math.atan2(delta.dy, delta.dx);
      tower.lockFor += dt;
      if (tower.lockFor < lanceLockDuration) return;
      tower.lock = null;
      tower.lockFor = 0;
    }
    final flight = switch (gun) {
      Gun.lance => .13,
      Gun.mortar => .76,
      Gun.arc => .09,
      Gun.repeater => .06 + (target.at - tower.at).distance / 1100,
    };
    final landing = gun == Gun.mortar && target.pursuit == null
        ? target.route
              .sample(
                target.progress +
                    target.type.speed *
                        flight *
                        (target.disabled ? .38 : 1) *
                        (isFlooded(target) ? .29 : 1),
              )
              .$1
        : target.at;
    final delta = landing - tower.at;
    tower.aim = math.atan2(delta.dy, delta.dx);
    tower.charge = 0;
    tower.kick = gun == Gun.lance || gun == Gun.mortar ? .27 : .11;
    rounds.add(
      Round(
        tower.at,
        target,
        gun,
        railOrder,
        flight,
        landing: landing,
        damageScale: tower.damageScale,
      ),
    );
    final cue = switch (gun) {
      Gun.repeater => Cue.repeater,
      Gun.lance => Cue.lance,
      Gun.mortar => Cue.mortar,
      Gun.arc => Cue.arc,
    };
    _emit(cue, tower.at, heavy: gun == Gun.lance || gun == Gun.mortar);
  }

  bool _inRange(Tower tower, Bogey enemy) =>
      (enemy.at - tower.at).distanceSquared <= tower.range * tower.range;

  Bogey? _findTarget(Tower tower) {
    Bogey? target;
    double best = double.infinity;
    for (final enemy in contacts) {
      if (!enemy.alive || !_inRange(tower, enemy)) continue;
      final armorPreference =
          tower.kind == Gun.lance && enemy.type == Contact.armor ? 72 : 0;
      final score = tower.kind == Gun.arc && isJamming(enemy)
          ? -10.0
          : enemy.pursuit != null && !docked
          ? 34 + (enemy.at - trainTarget).distance * .68
          : enemy.distanceToGate - armorPreference;
      if (score < best) {
        target = enemy;
        best = score;
      }
    }
    return target;
  }

  void _hitRounds(double dt) {
    for (final round in rounds) {
      round.time += dt;
      if (round.time < round.duration) continue;
      final enemy = round.target;
      if (round.gun == Gun.mortar) {
        _blast(round.endpoint, round.damageScale);
      } else if (enemy.alive) {
        switch (round.gun) {
          case Gun.lance:
            final drive = round.order == Order.drive && !enemy.disabled;
            _damage(
              enemy,
              (drive ? 37 : 79) * round.damageScale,
              heavy: true,
              disableDrive: drive,
            );
          case Gun.repeater:
            _damage(
              enemy,
              (enemy.type == Contact.armor ? 3 : 8) * round.damageScale,
            );
          case Gun.arc:
            _conduct(round.origin, enemy, round.damageScale);
          case Gun.mortar:
            break;
        }
      }
    }
    rounds.removeWhere((round) => round.time >= round.duration);
  }

  void _blast(Offset point, double damageScale) {
    _emit(Cue.mortarImpact, point, heavy: true);
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      final distance = (enemy.at - point).distance;
      if (distance > mortarRadius) continue;
      final falloff = 1 - .50 * distance / mortarRadius;
      _damage(
        enemy,
        (enemy.type == Contact.armor ? 33 : 46) * falloff * damageScale,
        heavy: true,
      );
    }
  }

  void _conduct(Offset source, Bogey primary, double damageScale) {
    final nearby = contacts
        .where(
          (enemy) =>
              enemy.alive &&
              enemy != primary &&
              (enemy.at - primary.at).distanceSquared <= 70 * 70,
        )
        .toList();
    nearby.sort(
      (a, b) => (a.at - primary.at).distanceSquared.compareTo(
        (b.at - primary.at).distanceSquared,
      ),
    );
    for (final (enemy, origin, damage) in [
      (primary, source, 22.0),
      for (final enemy in nearby.take(2)) (enemy, primary.at, 13.0),
    ]) {
      _emit(Cue.arcLink, enemy.at, from: origin);
      if (enemy.type == Contact.jammer) enemy.suppressed = 3.6;
      _damage(
        enemy,
        damage * damageScale * (enemy.type == Contact.armor ? .65 : 1),
      );
    }
  }

  void _damage(
    Bogey enemy,
    double amount, {
    bool heavy = false,
    bool disableDrive = false,
  }) {
    enemy.hp = math.max(0, enemy.hp - amount);
    enemy.flash = heavy ? .24 : .105;
    if (disableDrive) {
      enemy.disabled = true;
      enemy.demolitionTarget = null;
      if (enemy.type == Contact.demolition) enemy.windup = 0;
      drivesDisabled++;
      _emit(Cue.disable, enemy.at, heavy: true);
    }
    if (enemy.hp == 0) {
      enemy.alive = false;
      destroyed++;
      final reward = enemy.paysSalvage ? enemy.type.salvage : 0;
      salvage += reward;
      _emit(
        Cue.kill,
        enemy.at,
        heavy: enemy.type == Contact.armor,
        value: reward,
      );
    } else if (heavy) {
      _emit(Cue.hit, enemy.at, heavy: true);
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
  }) {
    final signal = Signal(cue, at, heavy: heavy, value: value, from: from);
    effects.add(signal);
    audioEvents.add(signal);
  }
}
