part of 'console_map.dart';

typedef CameraView = ({Offset center, double zoom});

class _CameraMove {
  _CameraMove(this.start, this.destination, this.duration, this.pullBack);

  final CameraView start;
  final CameraView Function() destination;
  final double duration, pullBack;
  double elapsed = 0;

  CameraView get view {
    final end = destination();
    final t = (elapsed / duration).clamp(0.0, 1.0);
    final ease = t * t * (3 - 2 * t);
    final arc = 4 * ease * (1 - ease);
    return (
      center: Offset.lerp(start.center, end.center, ease)!,
      zoom: start.zoom + (end.zoom - start.zoom) * ease - pullBack * arc,
    );
  }
}

class TacticalAlert {
  const TacticalAlert(this.at, this.label, {this.rear = false, this.approach});

  final Offset at;
  final String label;
  final bool rear;
  final RailPath? approach;
}

extension TacticalChart on ConsoleMap {
  Iterable<TacticalAlert> get tacticalAlerts sync* {
    if (run.imminentBreach case final threat?) {
      yield TacticalAlert(
        run.mission.exit,
        'Terminal at risk · ~${threat.seconds.ceil()}s',
        approach: threat.contact.route,
      );
    }

    for (final unit in run.contacts) {
      if (!unit.alive) continue;
      if (unit.demolitionTarget case final target?) {
        yield TacticalAlert(
          target.at,
          unit.onRails
              ? 'Rail battery aiming'
              : unit.rearPursuit
              ? 'Rear scout aiming'
              : 'Gun targeted',
          rear: unit.onRails,
        );
      } else if (unit.railAttackingTrain) {
        yield TacticalAlert(unit.at, 'Rail gun aiming', rear: true);
      }
    }

    for (final arrival in run.railArrivals.take(1)) {
      final seconds = arrival.opensIn(run.elapsed).ceil();
      final label = arrival.splits ? 'Depot wave / bypass' : 'Depot rail wave';
      yield TacticalAlert(
        arrival.at,
        seconds == 0 ? '$label entering' : '$label · ${seconds}s',
        rear: true,
        approach: arrival.route,
      );
    }
    if (run.roadReinforcement case final arrival?) {
      final seconds = arrival.opensIn(run.elapsed).ceil();
      yield TacticalAlert(
        arrival.entrance.at,
        seconds == 0
            ? 'Reinforcements entering'
            : 'Road reinforcements · ${seconds}s',
        rear: true,
        approach: arrival.entrance.path,
      );
    }
    final columns = run.rearArrivals.toList()
      ..sort(
        (a, b) => a.opensIn(run.elapsed).compareTo(b.opensIn(run.elapsed)),
      );
    for (final column in columns) {
      final seconds = column.opensIn(run.elapsed).ceil();
      yield TacticalAlert(
        column.entrance.at,
        seconds == 0 ? 'Rear column entering' : 'Rear column · ${seconds}s',
        rear: true,
        approach: column.entrance.path,
      );
    }
    if (run.loadingEntrance case final source?
        when run.loadingOpensIn != null) {
      yield TacticalAlert(
        source.at,
        'Rear raid · ${run.loadingOpensIn!.ceil()}s',
        rear: true,
        approach: source.path,
      );
    }
    if (run.reserveEntrance case final source?
        when run.reserveOpensIn != null) {
      yield TacticalAlert(
        source.at,
        'Reserve · ${run.reserveOpensIn!.ceil()}s',
        rear: true,
        approach: source.path,
      );
    }
    for (final unit in run.contacts) {
      if (!unit.alive || !unit.rearPursuit) continue;
      yield TacticalAlert(
        unit.at,
        run.docked
            ? 'Rear scout → terminal'
            : unit.scouting
            ? 'Rear patrol'
            : 'Rear pursuit',
        rear: true,
      );
    }
    for (final unit in run.contacts) {
      if (!unit.alive || unit.rearPursuit) continue;
      yield TacticalAlert(
        unit.at,
        unit.onRails
            ? unit.railCutoff
                  ? 'Cutoff train → terminal'
                  : run.huntsTrain(unit)
                  ? 'Rail pursuit'
                  : 'Rail attacker'
            : run.huntsTrain(unit)
            ? 'Train hunter'
            : 'Terminal attacker',
        rear: unit.onRails && run.huntsTrain(unit),
        approach: unit.route,
      );
    }
    if (run.raidOpensIn case final seconds? when run.raidIndex != null) {
      final stage = run.raidIndex!;
      final lanes = run.mission.waves[stage]
          .contactsOn(bypass: run.bypass)
          .map((contact) => contact.$2)
          .toSet();
      for (final lane in lanes) {
        if (run.mission.raidEntrances[stage][lane] case final source?) {
          yield TacticalAlert(
            source.at,
            seconds == 0 ? 'Raid entering' : 'Raid in ${seconds.ceil()}s',
            approach: source.path,
          );
        }
      }
    }
  }

  // Compare markers in screen space so a touch is usable at any chart scale.
  TacticalAlert? alertAt(Offset at) {
    TacticalAlert? nearest;
    var best = 25.0;
    for (final alert in tacticalAlerts) {
      final distance = (alert.at - at).distance * magnification;
      if (distance >= best) continue;
      nearest = alert;
      best = distance;
    }
    return nearest;
  }

  double trainHitDistance(Offset at, {required bool touch}) {
    final marker = run.visibleTrainMarker;
    if (marker == null) return double.infinity;
    final inputRadius = (touch ? 23 : 12) / magnification;
    var nearest = double.infinity;
    void consider(Offset position, double hullRadius) {
      final radius = math.max(hullRadius, inputRadius);
      final distance = (position - at).distanceSquared;
      if (distance <= radius * radius) nearest = math.min(nearest, distance);
    }

    if (run.distance < run.track.total) consider(marker, 21);
    for (final (index, offset) in Operation.coachOffsets.indexed) {
      if (run.distance - offset >= run.track.total) continue;
      consider(run.coachPose(index).$1, 14);
    }
    return nearest;
  }
}
