part of 'operation.dart';

enum RailStock {
  ram(16, 13, [], contactDamage: 9),
  pursuit(16, 48, [33], gunRange: 105, aimTime: 1.55, reloadTime: 6.4),
  battery(17, 55, [29, 44], gunRange: 132, aimTime: 1.9, reloadTime: 4.6),
  breaker(21, 30, [], contactDamage: 14);

  const RailStock(
    this.nose,
    this.tail,
    this.carOffsets, {
    this.contactDamage = 0,
    this.gunRange = 0,
    this.aimTime = 0,
    this.reloadTime = 0,
  });

  final double nose, tail;
  final List<double> carOffsets;
  final int contactDamage;
  final double gunRange, aimTime, reloadTime;
  double get gunOffset => carOffsets.isEmpty ? 0 : carOffsets.first;
  double get carRadius => this == pursuit ? 11 : 8;
}

const _railOpening = [
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
];
const _railScouts = [
  Contact.railRam,
  Contact.railRam,
  Contact.railBreaker,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railBreaker,
  Contact.railRam,
  Contact.railRam,
];
const _railBatteryColumn = [
  Contact.railRam,
  Contact.railBattery,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
];
const _railArmorColumn = [
  Contact.railRam,
  Contact.railBreaker,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railBattery,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
];
const _railSiege = [
  Contact.railRam,
  Contact.railBreaker,
  Contact.railRam,
  Contact.railBattery,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
  Contact.railRam,
  Contact.railBattery,
  Contact.railRam,
  Contact.railRam,
  Contact.railPursuit,
  Contact.railRam,
  Contact.railRam,
];

List<RailColumn> _campaignRailGroups(
  Mission mission,
  int stage,
  List<RailColumn> authored,
) {
  final opening = stage == 1;
  final closing = stage == mission._authoredWaves.length - 1;
  final barrage = _isRailBarrage(mission);
  final lateLeg = switch (mission.id) {
    'long-grade' ||
    'cinder-pass' ||
    'blackout-terminal' ||
    'aster-station' => true,
    _ => false,
  };
  final formation = authored.firstOrNull;
  final original =
      formation?.formation ??
      (opening
          ? _railOpening
          : closing
          ? _railSiege
          : stage == 2
          ? _railScouts
          : _railBatteryColumn);
  final reinforce = closing || lateLeg ? _railArmorColumn : _railBatteryColumn;
  final counts = _railRaidCounts(mission);
  final target = stage < counts.length ? counts[stage] : counts.last;
  final sizes = opening ? const [7, 5] : _railColumnSizes(target, 3);
  final base = [
    if (authored.isEmpty)
      ...original
    else
      for (final group in authored) ...group.formation,
    ...reinforce,
  ];
  final needed = sizes.fold(0, (sum, count) => sum + count);
  final stock = [for (var i = 0; i < needed; i++) base[i % base.length]];
  if (closing && mission.id == 'aster-station') {
    // Keep the closing manifest intact. Give a pursuit gun room behind its
    // faster ram screen and send the first breaker into a later group.
    final heavy = stock.indexOf(Contact.railBreaker);
    final trailingRam = stock.lastIndexOf(Contact.railRam);
    if (heavy >= 0 && trailingRam > heavy) {
      stock[heavy] = Contact.railRam;
      stock[trailingRam] = Contact.railBreaker;
    }
  }
  final delay = formation?.delay ?? (opening || stage.isEven ? 4.0 : 8.0);
  final gap = barrage && closing ? 6.0 : 19.0;
  final groups = <RailColumn>[];
  var first = 0;
  for (final (index, count) in sizes.indexed) {
    final split = formation?.splitAfter;
    final cutoff = split != null && split < first + count
        ? math.max(0, split - first)
        : null;
    groups.add(
      RailColumn(
        delay + index * gap,
        stock.sublist(first, first + count),
        splitAfter: cutoff,
        ahead: index * .25,
        headway: opening
            ? 2.1
            : barrage && closing
            ? .9
            : 1.65,
      ),
    );
    first += count;
  }
  return groups;
}

// The last stretch of the campaign gets a genuine barrage cadence; earlier
// legs keep the slower single-file release so they stay survivable.
bool _isRailBarrage(Mission mission) =>
    mission.campaignThreat != null ||
    const {
      'long-grade',
      'cinder-pass',
      'blackout-terminal',
      'aster-station',
    }.contains(mission.id);

List<int> _railRaidCounts(Mission mission) {
  const finale = 50;
  final raids = mission._authoredWaves.length;
  if (raids >= 6) {
    return [
      0,
      12,
      (finale * .45).round(),
      (finale * .62).round(),
      (finale * .8).round(),
      finale,
    ];
  }
  if (raids == 5) {
    return [0, 12, (finale * .56).round(), (finale * .8).round(), finale];
  }
  return [0, 12, (finale * .62).round(), finale];
}

List<int> _railColumnSizes(int total, int columns) {
  final each = total ~/ columns;
  final extra = total % columns;
  return [for (var i = 0; i < columns; i++) each + (i < extra ? 1 : 0)];
}

class RailColumn {
  const RailColumn(
    this.delay,
    this.formation, {
    this.splitAfter,
    this.ahead = 0,
    this.headway = RailArrival.spacing,
  });

  final double delay;
  final double ahead, headway;
  final List<Contact> formation;
  // Consists after this many departures take the unused branch if available.
  final int? splitAfter;
}

class RailArrival {
  RailArrival(
    this._run,
    this.column,
    this._scheduledRelease,
    this._stage,
    this._railMarker,
  );

  final Operation _run;
  final RailColumn column;
  final double _scheduledRelease;
  final int _stage;
  final double _railMarker;
  bool _warned = false;
  double get _progressRemaining => math.max(0, _railMarker - _run.distance);
  int _released = 0;
  static const spacing = 2.4;
  int get remaining => column.formation.length - _released;
  bool get splits => column.splitAfter != null && _run.mission.bypass != null;
  bool get nextCutsOff => splits && _released >= column.splitAfter!;
  RailPath get route => _run.track;
  double get previewEnd => math.min(route.total, 260);
  late final Path preview = _run.mission.track.alignment(to: previewEnd);
  Offset get at => route.points.first;
  double opensIn(double elapsed) => math.max(
    _progressRemaining / _run.driveLimit,
    math.max(_scheduledRelease, _run._nextRailDeparture) - elapsed,
  );
}

class RailWreck {
  RailWreck(this.kind, this.route, this.progress);

  static const fadeTime = .7;
  final Contact kind;
  final RailPath route;
  final double progress;
  double remaining = fadeTime;
  Offset get at => route.sample(progress).$1;
}

const _railGap = 8.0;
const _playerNose = 20.0;
const _playerTail = 60.0;
const _railAimSpeedFactor = .85;

extension RailEngagement on Operation {
  double railReloadTime(RailStock stock) =>
      stock == RailStock.pursuit && _isRailBarrage(mission)
      ? 4.5
      : stock.reloadTime;

  Offset railGunOrigin(Bogey unit) =>
      unit.route._pointAt(unit.progress - unit.railStock!.gunOffset);

  void _scheduleRailColumns(List<RailColumn> columns, int stage) {
    final next = mission.waves.elementAtOrNull(stage + 1);
    final start = mission.waves[stage].at;
    final interval = math.max(0.0, (next?.at ?? track.total) - start);
    for (final column in columns) {
      if (column.formation.isEmpty) continue;
      final arrival = RailArrival(
        this,
        column,
        _raidStarted! + _currentRaidLead + column.delay,
        stage,
        mission.usesSectorRaids
            ? math.min(track.total, start + interval * column.ahead)
            : 0,
      );
      _railArrivals.add(arrival);
    }
  }

  void _releaseRailArrivals() {
    final arrival = _railArrivals.firstOrNull;
    if (arrival == null) return;
    final opensIn = arrival.opensIn(elapsed);
    if (!arrival._warned && opensIn <= 6) {
      arrival._warned = true;
      _notify(
        arrival.splits
            ? 'Depot rail wave · some trains may take the bypass'
            : 'Depot rail wave · defend the rear',
        Cue.railWarning,
        arrival.at,
      );
    }
    if (opensIn > 0 ||
        (mission.usesSectorRaids || mission == saltland) &&
            distance < math.min(265, track.total * .24) ||
        contacts.where((unit) => unit.alive && unit.onRails).length >=
            (_isRailBarrage(mission) ? 44 : 24)) {
      return;
    }
    final type = arrival.column.formation[arrival._released];
    final stock = type.railStock!;
    final cutoff = arrival.nextCutsOff;
    RailPath route() =>
        cutoff ? (bypass ? mission.track : mission.bypass!) : track;
    final departure = route();
    const position = 0.0;
    final player = _railTrainCenter(departure);
    if (player != null &&
        player + _playerNose + _railGap > position - stock.tail &&
        player - _playerTail - _railGap < position + stock.nose) {
      return;
    }
    contacts.add(
      Bogey(
        _id++,
        Lane.upper,
        type,
        path: departure,
        railRoute: route,
        railCutoff: cutoff,
        hull: _contactHull(type, arrival._stage),
      )..progress = position,
    );
    if (arrival._released == 0) {
      _notify(
        'Enemy trains entering from the depot',
        Cue.railWarning,
        arrival.at,
      );
    }
    arrival._released++;
    _nextRailDeparture = elapsed + arrival.column.headway;
    if (arrival.remaining == 0) _railArrivals.removeAt(0);
  }

  double? _centerOn(
    RailPath path,
    RailPath source,
    double center,
    double nose,
    double tail,
  ) {
    if (identical(path, source)) return center;
    if (mission.bypass == null ||
        !(identical(path, mission.track) || identical(path, mission.bypass)) ||
        !(identical(source, mission.track) ||
            identical(source, mission.bypass))) {
      return null;
    }
    if (center - tail <= mission.switchDistance) return center;
    if (mission.sharedRailRunIn <= 0 ||
        center + nose < mission.railJoinAt(source)) {
      return null;
    }
    return path.total - (source.total - center);
  }

  double? _railTrainCenter(RailPath on) =>
      docked ? null : _centerOn(on, track, distance, _playerNose, _playerTail);

  double _trainTrafficLimit() {
    if (berthing) return double.infinity;
    final path = track;
    var limit = double.infinity;
    for (final unit in contacts) {
      if (!unit.alive || !unit.onRails) continue;
      final route = unit.route;
      final stock = unit.railStock!;
      final mapped = _centerOn(
        path,
        route,
        unit.progress,
        stock.nose,
        stock.tail,
      );
      if (mapped == null) continue;
      final approachingMerge =
          !identical(route, path) &&
          mapped + stock.nose >= mission.railJoinAt(path) &&
          distance + _playerNose < mission.railJoinAt(path);
      if (mapped < distance && !approachingMerge) continue;
      final safelyBehind = mapped - stock.tail - _playerNose - _railGap;
      // A vehicle on a different branch can approach its merge signal even
      // while the other route is occupied. It needs room to enter the trunk.
      final boundary = approachingMerge
          ? math.max(mission.railJoinAt(path) - _playerNose - .5, safelyBehind)
          : safelyBehind;
      limit = math.min(limit, boundary);
    }

    return limit;
  }

  void _leaveRailWreck(Bogey unit) =>
      _railWrecks.add(RailWreck(unit.type, unit.route, unit.progress));

  void _advanceRailTraffic(double dt) {
    for (final wreck in _railWrecks) {
      wreck.remaining -= dt;
    }
    _railWrecks.removeWhere((wreck) => wreck.remaining <= 0);
    final traffic = contacts
        .where((unit) => unit.alive && unit.onRails)
        .toList();
    traffic.sort((a, b) {
      final order = a.distanceToGate.compareTo(b.distanceToGate);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    for (final unit in traffic) {
      if (trainHull == 0 || integrity == 0) break;
      _advanceRailUnit(unit, dt);
    }
  }

  void _advanceRailUnit(Bogey unit, double dt) {
    final stock = unit.railStock!;
    final route = unit.route;
    unit.reload = math.max(0.0, unit.reload - dt);
    final player = _railTrainCenter(route);
    final follows = player != null && player >= unit.progress;
    final sharedApproach =
        follows &&
        !identical(route, track) &&
        player - _playerTail > mission.switchDistance &&
        unit.progress + stock.nose < mission.railJoinAt(route);
    final tail = follows ? player - _playerTail : double.infinity;
    final attackCap =
        tail -
        stock.nose -
        (stock.contactDamage > 0 && !unit.railCutoff ? 0 : _railGap);
    final playerLimit = sharedApproach
        ? math.max(mission.railJoinAt(route) - stock.nose - .5, attackCap)
        : attackCap;
    final canAttackTrain = !unit.railCutoff && follows && !sharedApproach;
    final armed = !unit.disabled && unit.tetherRemaining == 0;

    final aiming = switch (stock) {
      RailStock.battery =>
        !unit.railCutoff && armed && _aimRailBattery(unit, dt),
      RailStock.pursuit => canAttackTrain && armed && _aimRailPursuit(unit, dt),
      _ => false,
    };
    if (!aiming) {
      unit.demolitionTarget = null;
      unit.railAttackingTrain = false;
      unit.windup = 0;
    }

    final end = route.total - stock.nose;
    final limit = math.min(end, playerLimit);
    final speed =
        unit.type.speed * unit.driveFactor * (aiming ? _railAimSpeedFactor : 1);
    final next = math.max(
      unit.progress,
      math.min(limit, unit.progress + speed * dt),
    );
    unit.motionSpeed = dt > 0 ? (next - unit.progress) / dt : 0;
    unit.progress = next;

    if (stock.contactDamage > 0 &&
        canAttackTrain &&
        attackCap <= end &&
        next >= attackCap - .001) {
      final damage = unit.disabled
          ? (stock.contactDamage / 2).ceil()
          : stock.contactDamage;
      _railTrainHit(unit, damage, crash: true);
      unit.alive = false;
      _leaveRailWreck(unit);
    } else if (next >= end - .001 && (!follows || docked)) {
      _emit(Cue.railCrash, route.sample(route.total).$1, heavy: true);
      _breachGate(unit);
    }
  }

  bool _aimRailPursuit(Bogey unit, double dt) {
    if (unit.reload > 0) return false;
    final stock = unit.railStock!;
    final origin = railGunOrigin(unit);
    final target = coachPose(1).$1;
    if ((target - origin).distanceSquared > stock.gunRange * stock.gunRange ||
        !_railClearShot(unit, origin, target)) {
      return false;
    }
    if (!unit.railAttackingTrain) {
      _notify('Rail gun lining up on the rear coach', null, target);
    }
    unit.railAttackingTrain = true;
    unit.windup += dt;
    if (unit.windup >= stock.aimTime) {
      _railTrainHit(unit, 9);
      unit.railAttackingTrain = false;
      unit.windup = 0;
      unit.reload = railReloadTime(stock);
    }
    return true;
  }

  bool _aimRailBattery(Bogey unit, double dt) {
    if (unit.reload > 0) return false;
    final stock = unit.railStock!;
    final origin = railGunOrigin(unit);
    var tower = unit.demolitionTarget;
    bool reachable(Tower pad) =>
        (pad.at - origin).distanceSquared <= stock.gunRange * stock.gunRange &&
        _railClearShot(unit, origin, pad.at);
    if (tower != null &&
        (!identical(towers[tower.pad], tower) || !reachable(tower))) {
      tower = null;
      unit.windup = 0;
    }
    if (tower == null) {
      var closest = double.infinity;
      for (final pad in towers.values) {
        final distance = (pad.at - origin).distanceSquared;
        if (distance >= closest || !reachable(pad)) continue;
        tower = pad;
        closest = distance;
      }
      if (tower == null) return false;
      unit.demolitionTarget = tower;
      _notify(
        'Rail battery targeting gun ${tower.pad + 1}',
        Cue.intercept,
        tower.at,
      );
    }
    unit.windup += dt;
    if (unit.windup >= stock.aimTime) {
      _emit(Cue.railFire, origin, from: tower.at, heavy: true);
      _hitPad(tower, 22, origin);
      unit.windup = 0;
      unit.demolitionTarget = null;
      unit.reload = railReloadTime(stock);
    }
    return true;
  }

  bool _railClearShot(Bogey shooter, Offset origin, Offset target) {
    final shot = Rect.fromPoints(origin, target);
    bool intersects(Offset center, double radius) {
      if (center.dx < shot.left - radius ||
          center.dx > shot.right + radius ||
          center.dy < shot.top - radius ||
          center.dy > shot.bottom + radius) {
        return false;
      }
      return _flightEntry(origin, target, center, radius).isFinite;
    }

    for (final unit in contacts) {
      final stock = unit.railStock;
      if (!unit.alive || stock == null || identical(unit, shooter)) continue;
      if (intersects(unit.at, unit.type.radius)) return false;
      for (final center in unit._railCenters(stock)) {
        if (intersects(center, stock.carRadius)) return false;
      }
    }
    return true;
  }

  void _railTrainHit(Bogey unit, int damage, {bool crash = false}) {
    final coach = coachPose(1).$1;
    final origin = crash ? unit.at : railGunOrigin(unit);
    _emit(
      crash ? Cue.railCrash : Cue.railFire,
      crash ? coach : origin,
      from: crash ? origin : coach,
      heavy: true,
    );
    _hitTrain(damage, 1, origin, slowFor: crash ? 1.0 : .55);
  }
}
