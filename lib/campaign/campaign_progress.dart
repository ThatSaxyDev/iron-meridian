import 'dart:convert';
import 'dart:math' as math;

import '../gameplay/simulation/operation.dart';

const cargoName = 'Aster relay core';
const initialCampaign = CampaignProgress._([], maxTrainHull, 150);
const departureStation = 'Port Kestrel';
const destinationStation = 'Aster Station';
const campaignLegCount = 18;
const _salvageCap = 235;
const _repairCost = 35;
const _repairHull = 25;
const _regions = [
  'Kestrel Coast',
  'Inland Waterways',
  'Eastern Mainline',
  'Polar Coast',
  'Meridian Basin',
  'Western Return',
];
const serviceStations = {
  'Ravine Exchange',
  'Mason Depot',
  'Signal Divide',
  'Winter Port',
  'Meridian Quay',
  'Delta Exchange',
  'Aster Outer Junction',
};

// Preserve the repair history of journeys that used the retired stop.
const _legacyServiceStation = 'Aster Approach';

class CampaignProgress {
  const CampaignProgress._(
    this.completed,
    this.hull,
    this.supplies, {
    this.selected,
    this.serviced = const {},
    this.previousDelivery = false,
  });
  final List<String> completed;
  final int hull, supplies;
  final String? selected;
  final Set<String> serviced;
  final bool previousDelivery;

  static final operations = {
    for (final mission in campaignMissions) mission.id: mission,
  };
  int get leg => completed.length;
  String get region => _regions[(complete ? leg - 1 : leg) ~/ 3];
  String get station =>
      completed.isEmpty ? departureStation : operations[completed.last]!.to;
  bool get complete => station == destinationStation;
  List<Mission> get available =>
      campaignMissions.where((mission) => mission.from == station).toList();
  Mission get mission =>
      selected == null ? available.first : operations[selected]!;
  bool get atService =>
      !complete &&
      serviceStations.contains(station) &&
      !serviced.contains(station);
  ({String station, int legs})? get nextService {
    var origin = station;
    var legs = 0;
    while (origin != destinationStation) {
      final next = legs == 0
          ? mission
          : operations.values.firstWhere(
              (operation) => operation.from == origin,
            );
      origin = next.to;
      legs++;
      if (serviceStations.contains(origin)) {
        return (station: origin, legs: legs);
      }
    }
    return null;
  }

  bool get canRepair =>
      atService && hull < maxTrainHull && supplies >= _repairCost;
  String? get repairHint {
    if (!atService || canRepair) return null;
    if (hull >= maxTrainHull) return 'Train undamaged';
    return 'Need ${_repairCost - supplies} more salvage';
  }

  CampaignProgress choose(Mission mission) {
    if (!available.contains(mission)) throw StateError('Route is unavailable.');
    return CampaignProgress._(
      completed,
      hull,
      supplies,
      selected: mission.id,
      serviced: serviced,
      previousDelivery: previousDelivery,
    );
  }

  CampaignProgress repair() {
    if (!canRepair) return this;
    return CampaignProgress._(
      completed,
      (hull + _repairHull).clamp(1, maxTrainHull),
      supplies - _repairCost,
      selected: selected,
      serviced: {...serviced, station},
      previousDelivery: previousDelivery,
    );
  }

  Operation open() => Operation(
    mission: mission,
    hull: hull,
    supplies: supplies,
    campaignLeg: leg,
  );

  bool canReplay(Mission mission) =>
      completed.contains(mission.id) ||
      previousDelivery && mission.to == destinationStation;

  Operation replay(Mission mission) {
    final originalLeg =
        previousDelivery &&
            mission.to == destinationStation &&
            !completed.contains(mission.id)
        ? campaignLegCount - 1
        : completed.indexOf(mission.id);
    if (originalLeg < 0) throw StateError('Operation has not been cleared.');
    if (originalLeg == 0) {
      return Operation(mission: mission, supplies: initialCampaign.supplies);
    }
    return Operation(mission: mission, campaignLeg: originalLeg);
  }

  CampaignProgress finish(Operation operation) {
    if (complete ||
        operation.mission != mission ||
        operation.phase != Phase.won) {
      throw StateError(
        'Only the current cleared operation can advance the campaign.',
      );
    }
    return CampaignProgress._(
      List.unmodifiable([...completed, mission.id]),
      operation.trainHull,
      math.min(operation.salvage, _salvageCap),
      serviced: serviced,
      previousDelivery: previousDelivery,
    );
  }

  String encode() => jsonEncode({
    'v': 3,
    'completed': completed,
    'next': selected,
    'hull': hull,
    'supplies': supplies,
    'serviced': serviced.toList(),
    if (previousDelivery) 'previousDelivery': true,
  });

  static CampaignProgress? decode(String? value) {
    if (value == null) return null;
    try {
      final data = jsonDecode(value);
      if (data is! Map<String, dynamic>) return null;
      final hull = data['hull'];
      final supplies = data['supplies'];
      if (hull is! int ||
          hull < 1 ||
          hull > maxTrainHull ||
          supplies is! int ||
          supplies < 0 ||
          supplies > _salvageCap) {
        return null;
      }
      if (data['v'] == 1) {
        // The original destination is now the first inland exchange.
        final legacy = data['leg'];
        if (legacy is! int || legacy < 0 || legacy > 2) return null;
        return CampaignProgress._(
          ['switchyard', 'viaduct'].take(legacy).toList(growable: false),
          hull,
          _restoreSalvage(legacy, supplies),
        );
      }
      final legacyRoute = data['v'] == 2;
      if (!legacyRoute && data['v'] != 3) return null;
      final history = data['completed'];
      final service = data['serviced'];
      var next = data['next'];
      final archived = data['previousDelivery'];
      if (history is! List ||
          service is! List ||
          archived != null && archived is! bool ||
          next != null && next is! String) {
        return null;
      }
      var station = departureStation;
      final traversed = <String>[];
      final visited = {station};
      var previousDelivery = archived == true;
      for (final (index, id) in history.indexed) {
        if (legacyRoute &&
            station == 'Aster Approach' &&
            id == 'aster-station' &&
            index == history.length - 1) {
          previousDelivery = true;
          break;
        }
        final mission = operations[id];
        if (id is! String ||
            mission == null ||
            mission.from != station ||
            !visited.add(mission.to)) {
          return null;
        }
        station = mission.to;
        traversed.add(id);
      }
      if (legacyRoute &&
          station == 'Aster Approach' &&
          next == 'aster-station') {
        next = null;
      }
      if (previousDelivery && !visited.contains('Aster Approach')) return null;
      final repaired = <String>{};
      for (final id in service) {
        if (id is! String ||
            (!serviceStations.contains(id) && id != _legacyServiceStation) ||
            !visited.contains(id)) {
          return null;
        }
        repaired.add(id);
      }
      if (next != null && operations[next]?.from != station) return null;
      return CampaignProgress._(
        List.unmodifiable(traversed),
        hull,
        _restoreSalvage(traversed.length, supplies),
        selected: next as String?,
        serviced: Set.unmodifiable(repaired),
        previousDelivery: previousDelivery,
      );
    } on FormatException {
      return null;
    }
  }

  // Leg-zero saves capture the departure wallet before any purchases.
  static int _restoreSalvage(int completedLegs, int supplies) =>
      completedLegs == 0 && supplies == 120
      ? initialCampaign.supplies
      : supplies;
}
