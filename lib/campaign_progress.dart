import 'dart:convert';

import 'operation.dart';

const cargoName = 'Aster relay core';
const initialCampaign = CampaignProgress._([], maxTrainHull, 95);
const departureStation = 'Port Kestrel';
const destinationStation = 'Aster Station';
const serviceStations = {'Ravine Exchange', 'Mason Depot'};

class CampaignProgress {
  const CampaignProgress._(
    this.completed,
    this.hull,
    this.supplies, {
    this.selected,
    this.serviced = const {},
  });
  final List<String> completed;
  final int hull, supplies;
  final String? selected;
  final Set<String> serviced;

  static final operations = {
    for (final mission in campaignMissions) mission.id: mission,
  };
  int get leg => completed.length;
  String get station =>
      completed.isEmpty ? departureStation : operations[completed.last]!.to;
  bool get complete => station == destinationStation;
  List<Mission> get available =>
      campaignMissions.where((mission) => mission.from == station).toList();
  Mission get mission =>
      selected == null ? available.first : operations[selected]!;
  bool get canRepair =>
      !complete &&
      serviceStations.contains(station) &&
      !serviced.contains(station) &&
      hull < maxTrainHull &&
      supplies >= 130;

  CampaignProgress choose(Mission mission) {
    if (!available.contains(mission)) throw StateError('Route is unavailable.');
    return CampaignProgress._(
      completed,
      hull,
      supplies,
      selected: mission.id,
      serviced: serviced,
    );
  }

  CampaignProgress repair() {
    if (!canRepair) return this;
    return CampaignProgress._(
      completed,
      (hull + 25).clamp(1, maxTrainHull),
      supplies - 35,
      selected: selected,
      serviced: {...serviced, station},
    );
  }

  Operation open() => Operation(
    mission: mission,
    hull: hull,
    supplies: supplies,
    campaignLeg: leg,
  );

  Operation replay(Mission mission) {
    final originalLeg = completed.indexOf(mission.id);
    if (originalLeg < 0) throw StateError('Operation has not been cleared.');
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
      operation.salvage.clamp(95, 220),
      serviced: serviced,
    );
  }

  String encode() => jsonEncode({
    'v': 2,
    'completed': completed,
    'next': selected,
    'hull': hull,
    'supplies': supplies,
    'serviced': serviced.toList(),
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
          supplies < 95 ||
          supplies > 220) {
        return null;
      }
      if (data['v'] == 1) {
        // The original destination is now the first inland exchange.
        final legacy = data['leg'];
        if (legacy is! int || legacy < 0 || legacy > 2) return null;
        return CampaignProgress._(
          ['switchyard', 'viaduct'].take(legacy).toList(growable: false),
          hull,
          supplies,
        );
      }
      if (data['v'] != 2) return null;
      final history = data['completed'];
      final service = data['serviced'];
      final next = data['next'];
      if (history is! List ||
          service is! List ||
          next != null && next is! String) {
        return null;
      }
      var station = departureStation;
      final traversed = <String>[];
      final visited = {station};
      for (final id in history) {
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
      final repaired = <String>{};
      for (final id in service) {
        if (id is! String ||
            !serviceStations.contains(id) ||
            !visited.contains(id)) {
          return null;
        }
        repaired.add(id);
      }
      if (next != null && operations[next]?.from != station) return null;
      return CampaignProgress._(
        List.unmodifiable(traversed),
        hull,
        supplies,
        selected: next as String?,
        serviced: Set.unmodifiable(repaired),
      );
    } on FormatException {
      return null;
    }
  }
}
