part of '../operation.dart';

enum Facility { flood, scan, load, requiredScan }

const _campaignLongitudinalScale = 1.16;

class Mission {
  Mission({
    required this.id,
    required this.name,
    required this.from,
    required this.to,
    required Rect chart,
    required RailPath track,
    required List<RailPath> approaches,
    required List<Offset> pads,
    required List<Wave> waves,
    required List<(String, Offset)> sectors,
    RailPath? bypass,
    this.switchNode,
    this.routeLabels = const ('Direct line', 'Bypass'),
    this.waveEntries,
    this.longitudinalScale = 1,
    Offset? sluice,
    this.interceptNode = 2,
    List<double> supplyStops = const [],
    this.supplyValue = 80,
    this.openingRaidSalvage = 0,
    this.brief = 'Defend the train and keep the terminal intact.',
    this.warning = 4,
    this.velocity = 15.2,
    this.coast = 4.3,
    this.facility,
    Offset? facilityPoint,
    this.transferTime = 0,
    this.campaignThreat,
  }) : assert(openingRaidSalvage >= 0 && openingRaidSalvage <= supplyValue),
       assert(openingRaidSalvage == 0 || supplyStops.isNotEmpty),
       _authoredChart = chart,
       authoredTrack = track,
       authoredBypass = bypass,
       authoredApproaches = approaches,
       _authoredPads = pads,
       _authoredWaves = waves,
       _authoredSectors = sectors,
       _authoredSluice = sluice,
       _authoredSupplies = supplyStops,
       _authoredFacility = facilityPoint;

  final String id, name, from, to;
  final Rect _authoredChart;
  final RailPath authoredTrack;
  final RailPath? authoredBypass;
  final List<RailPath> authoredApproaches;
  final List<Offset> _authoredPads;
  final List<Wave> _authoredWaves;
  final List<(String, Offset)> _authoredSectors;
  final List<double> _authoredSupplies;
  final Offset? _authoredSluice, _authoredFacility;
  final int? switchNode;
  final (String, String) routeLabels;
  final List<List<int>>? waveEntries;
  final int interceptNode;
  final int supplyValue;
  final int openingRaidSalvage;
  final String brief;
  final double warning, velocity, coast, transferTime, longitudinalScale;
  final double? campaignThreat;
  final Facility? facility;

  // Expand the campaign's longitudinal distance without moving its
  // authored sector anchors relative to the corresponding rail segment.
  Offset _project(Offset at) => Offset(at.dx * longitudinalScale, at.dy);
  late final Rect chart = Rect.fromPoints(
    _project(_authoredChart.topLeft),
    _project(_authoredChart.bottomRight),
  );
  late final RailPath track = authoredTrack._stretchX(longitudinalScale);
  late final RailPath? bypass = authoredBypass?._stretchX(longitudinalScale);
  late final List<RailPath> approaches = [
    for (final road in authoredApproaches) road._stretchX(longitudinalScale),
  ];
  late final List<Offset> pads = _authoredPads
      .map(_project)
      .toList(growable: false);
  late final List<(String, Offset)> sectors = [
    for (final (label, at) in _authoredSectors) (label, _project(at)),
  ];
  late final List<double> supplyStops = [
    for (final stop in _authoredSupplies)
      authoredTrack._remapDistance(stop, track),
  ];
  late final List<Wave> waves = !usesSectorRaids
      ? _authoredWaves
      : [
          for (final (stage, wave) in _authoredWaves.indexed)
            Wave(
              authoredTrack._remapDistance(wave.at, track),
              wave.name,
              wave.contacts,
              bypassContacts: wave.bypassContacts,
              rear: wave.rear,
              rail: stage == 0
                  ? const []
                  : _campaignRailGroups(this, stage, wave.rail),
            ),
        ];
  late final Offset? sluice = _authoredSluice == null
      ? null
      : _project(_authoredSluice);
  late final Offset? facilityPoint = _authoredFacility == null
      ? null
      : _project(_authoredFacility);

  bool get usesSectorRaids => waveEntries != null;
  bool get usesSaltlandTerrain => id == saltland.id;
  late final raidEntrances = _buildRaidEntrances();
  late final roadEntrances = List<RaidEntrance>.unmodifiable(
    raidEntrances.expand((entries) => entries.values).toSet(),
  );

  List<Map<Lane, RaidEntrance>> _buildRaidEntrances() {
    final byNode = <(Lane, int), RaidEntrance>{};
    RaidEntrance at(int stage, Lane lane) {
      final node = waveEntries?[stage][lane.index] ?? 0;
      return byNode.putIfAbsent((lane, node), () => _entrance(lane, node));
    }

    return [
      for (var stage = 0; stage < waves.length; stage++)
        {for (final lane in Lane.values) lane: at(stage, lane)},
    ];
  }

  RaidEntrance _entrance(Lane lane, int node) {
    final parent = approaches[lane.index];
    final merge = parent.points[node];
    if (!usesSectorRaids) {
      return RaidEntrance(lane, parent, parent.lengths[interceptNode]);
    }
    final delta = parent.points[node + 1] - merge;
    final forward = delta / delta.distance;
    final outward =
        Offset(-forward.dy, forward.dx) * (lane == Lane.upper ? -1 : 1);
    final edge = chart.deflate(14);
    Offset inside(Offset point) => Offset(
      point.dx.clamp(edge.left, edge.right),
      point.dy.clamp(edge.top, edge.bottom),
    );
    final road = RailPath([
      inside(merge - forward * 88 + outward * 112),
      inside(merge - forward * 30 + outward * 44),
      ...parent.points.skip(node),
    ], curved: true);
    return RaidEntrance(lane, road, road.lengths[node == 0 ? 3 : 2]);
  }

  Offset get exit => track.points.last;
  late final RailPath berth = _terminalBerth();
  late final double sharedRailRunIn = _sharedRailSuffix();

  RailPath _terminalBerth() {
    final (_, heading) = track.sample(track.total);
    return RailPath([exit, exit + Offset.fromDirection(heading, 72)]);
  }

  double _sharedRailSuffix() {
    final other = bypass;
    if (other == null) return 0;
    var mainIndex = track._drawingPoints.length - 1;
    var alternateIndex = other._drawingPoints.length - 1;
    while (mainIndex > 0 &&
        alternateIndex > 0 &&
        (track._drawingPoints[mainIndex - 1] -
                    other._drawingPoints[alternateIndex - 1])
                .distanceSquared <
            1e-8) {
      mainIndex--;
      alternateIndex--;
    }
    final commonLength = track.total - track._distances[mainIndex];
    if (mainIndex == 0 || alternateIndex == 0) return commonLength;

    // Curves can leave the same tangent at different distances. Count the
    // overlap of their remaining straight segments into the shared trunk.
    final main =
        track._drawingPoints[mainIndex] - track._drawingPoints[mainIndex - 1];
    final alternate =
        other._drawingPoints[alternateIndex] -
        other._drawingPoints[alternateIndex - 1];
    final cross = main.dx * alternate.dy - main.dy * alternate.dx;
    final dot = main.dx * alternate.dx + main.dy * alternate.dy;
    return dot > 0 && cross.abs() < 1e-5 * main.distance * alternate.distance
        ? commonLength + math.min(main.distance, alternate.distance)
        : commonLength;
  }

  double railJoinAt(RailPath route) => route.total - sharedRailRunIn;
  Offset? get switchPoint =>
      switchNode == null ? null : track.sample(switchDistance).$1;
  double get switchDistance =>
      switchNode == null ? double.infinity : track.lengths[switchNode!];
  double get floodStart => approaches[1].lengths[2];
  double get floodEnd => approaches[1].lengths[5];
}

class RaidEntrance {
  const RaidEntrance(
    this.lane,
    this.path,
    this.interceptAfter, {
    this.railDistance,
  });
  final Lane lane;
  final RailPath path;
  final double interceptAfter;
  final double? railDistance;
  Offset get at => path.points.first;
}

final saltland = Mission(
  id: 'saltland',
  name: 'Saltland Training',
  from: 'Depot',
  to: 'Evac Gate',
  chart: field,
  track: transit,
  approaches: approaches,
  pads: hardpoints,
  waves: waves,
  sluice: sluice,
  sectors: const [
    ('Salt Ridge', Offset(681, 100)),
    ('Floodplain', Offset(476, 611)),
  ],
);

const _junction = Offset(890, 725);
const _westPortal = Offset(3920, 640);

final switchyard = Mission(
  id: 'switchyard',
  longitudinalScale: _campaignLongitudinalScale,
  routeLabels: ('Yard main', 'Service loop'),
  name: 'Switchyard',
  brief: 'Stage a crossfire at the freight apron. The short service loop rejoins at the loading sheds, before the shared loop around the export sheds.',
  from: 'Port Kestrel',
  to: 'Harrow Junction',
  chart: const Rect.fromLTWH(0, 0, 4100, 1500),
  switchNode: 3,
  supplyStops: const [135, 1020, 1800, 2500, 3150, 3700, 4230],
  interceptNode: 1,
  track: RailPath(
    const [
      Offset(120, 925),
      Offset(430, 925),
      Offset(650, 725),
      _junction,
      Offset(1230, 475),
      Offset(1740, 475),
      Offset(2050, 615),
      Offset(2420, 615),
      Offset(2590, 845),
      Offset(2490, 1110),
      Offset(2680, 1335),
      Offset(2995, 1305),
      Offset(3205, 1105),
      Offset(3300, 850),
      Offset(3520, 640),
      _westPortal,
    ],
    curved: true,
    switchNode: 3,
  ),
  bypass: RailPath(
    const [
      Offset(120, 925),
      Offset(430, 925),
      Offset(650, 725),
      _junction,
      Offset(1135, 855),
      Offset(1470, 935),
      Offset(1770, 912),
      Offset(1960, 792),
      Offset(2050, 615),
      Offset(2420, 615),
      Offset(2590, 845),
      Offset(2490, 1110),
      Offset(2680, 1335),
      Offset(2995, 1305),
      Offset(3205, 1105),
      Offset(3300, 850),
      Offset(3520, 640),
      _westPortal,
    ],
    curved: true,
    switchNode: 3,
  ),
  approaches: [
    RailPath(const [
      Offset(45, 600),
      Offset(375, 700),
      Offset(900, 535),
      Offset(1380, 440),
      Offset(1830, 400),
      Offset(2290, 470),
      Offset(2780, 550),
      Offset(3280, 510),
      _westPortal,
    ]),
    RailPath(const [
      Offset(65, 1180),
      Offset(405, 1060),
      Offset(850, 1000),
      Offset(1380, 1080),
      Offset(1930, 1060),
      Offset(2450, 880),
      Offset(2850, 875),
      Offset(3370, 890),
      _westPortal,
    ]),
  ],
  pads: const [
    Offset(282, 800),
    Offset(290, 1000),
    Offset(780, 642),
    Offset(783, 875),
    Offset(1200, 535),
    Offset(1305, 1052),
    Offset(1770, 535),
    Offset(1695, 1005),
    Offset(2170, 536),
    Offset(2380, 916),
    Offset(2715, 664),
    Offset(2820, 850),
    Offset(3185, 635),
    Offset(3340, 847),
    Offset(3670, 565),
    Offset(3660, 730),
    Offset(2520, 782),
    Offset(2565, 1045),
    Offset(2700, 1242),
    Offset(2940, 1218),
    Offset(3072, 1035),
    Offset(512, 856),
  ],
  supplyValue: 72,
  openingRaidSalvage: 30,
  waves: const [
    Wave(0, 'PORT APPROACH', [
      (0, Lane.upper, Contact.scout),
      (1, Lane.upper, Contact.scout),
      (3, Lane.lower, Contact.scout),
      (4, Lane.lower, Contact.scout),
      (7, Lane.upper, Contact.interceptor),
      (12, Lane.lower, Contact.jammer),
    ]),
    Wave(515, 'JUNCTION SKIRMISH', [
      (0, Lane.upper, Contact.interceptor),
      (2, Lane.lower, Contact.armor),
      (3, Lane.lower, Contact.scout),
      (4, Lane.lower, Contact.scout),
      (7, Lane.upper, Contact.scout),
      (11, Lane.upper, Contact.scout),
    ]),
    Wave(
      1130,
      'FREIGHT DISTRICT',
      [
        (0, Lane.upper, Contact.armor),
        (1, Lane.upper, Contact.scout),
        (2, Lane.upper, Contact.scout),
        (4, Lane.lower, Contact.demolition),
        (5, Lane.lower, Contact.scout),
        (6, Lane.lower, Contact.scout),
        (12, Lane.upper, Contact.scout),
      ],
      rear: [
        RearColumn(3, Lane.lower, 0, 2),
        RearColumn(7, Lane.upper, 0.82, 2),
      ],
    ),
    Wave(
      1930,
      'PURSUIT GROUP',
      [
        (0, Lane.upper, Contact.jammer),
        (3, Lane.lower, Contact.armor),
        (4, Lane.lower, Contact.scout),
        (5, Lane.lower, Contact.scout),
        (8, Lane.upper, Contact.interceptor),
        (9, Lane.upper, Contact.scout),
        (10, Lane.upper, Contact.scout),
      ],
      rear: [RearColumn(3, Lane.upper, 0, 2)],
      rail: [RailColumn(5, _railBatteryColumn, splitAfter: 11)],
    ),
    Wave(
      3000,
      'EXPORT GROUNDS RAID',
      [
        (0, Lane.upper, Contact.scout),
        (1, Lane.upper, Contact.scout),
        (3, Lane.lower, Contact.armor),
        (4, Lane.lower, Contact.scout),
        (6, Lane.upper, Contact.jammer),
        (8, Lane.lower, Contact.scout),
      ],
      rear: [
        RearColumn(2, Lane.lower, 0, 2),
        RearColumn(5, Lane.upper, 0.42, 2),
        RearColumn(8, Lane.upper, 0.89, 2),
      ],
    ),
    Wave(
      4010,
      'TERMINAL ASSAULT',
      [
        (0, Lane.upper, Contact.armor),
        (1, Lane.upper, Contact.scout),
        (2, Lane.upper, Contact.scout),
        (4, Lane.lower, Contact.jammer),
        (5, Lane.lower, Contact.scout),
        (6, Lane.lower, Contact.scout),
        (9, Lane.upper, Contact.interceptor),
        (10, Lane.lower, Contact.scout),
        (11, Lane.lower, Contact.armor),
      ],
      rear: [
        RearColumn(1, Lane.upper, 0, 2),
        RearColumn(2, Lane.lower, 0.025, 2),
        RearColumn(4, Lane.upper, 0.5, 2),
        RearColumn(6, Lane.lower, 0.96, 2),
      ],
    ),
  ],
  waveEntries: const [
    [0, 0],
    [2, 2],
    [3, 3],
    [4, 4],
    [6, 6],
    [7, 7],
  ],
  sectors: const [
    ('PORT KESTREL', Offset(430, 545)),
    ('FREIGHT DISTRICT', Offset(1800, 795)),
    ('EXPORT GROUNDS', Offset(2780, 1440)),
  ],
);

final viaduct = Mission(
  id: 'viaduct',
  longitudinalScale: _campaignLongitudinalScale,
  routeLabels: ('North Span', 'Low Ford'),
  name: 'Harrow Viaduct',
  from: 'Harrow Junction',
  to: 'Ravine Exchange',
  brief: 'Hold the entrance bank and then commit to the North Span or Low Ford. The crossings separate before the ravine and meet again at Ravine Exchange.',
  chart: const Rect.fromLTRB(3770, -430, 7140, 2250),
  interceptNode: 1,
  switchNode: 2,
  supplyStops: const [135, 715, 1480, 2150, 2690, 3350, 3850],
  track: RailPath(
    const [
      _westPortal,
      Offset(4230, 696),
      Offset(4620, 703),
      Offset(4850, 446),
      Offset(5075, 157),
      Offset(5010, -137),
      Offset(5275, -241),
      Offset(5630, -232),
      Offset(5860, -64),
      Offset(5925, 297),
      Offset(6065, 485),
      Offset(6250, 725),
      Offset(6570, 1000),
      Offset(6940, 1000),
    ],
    curved: true,
    switchNode: 2,
    curveTrim: 160,
  ),
  bypass: RailPath(
    const [
      _westPortal,
      Offset(4230, 696),
      Offset(4620, 703),
      Offset(4840, 989),
      Offset(5000, 1245),
      Offset(5110, 1670),
      Offset(5270, 2040),
      Offset(5670, 2110),
      Offset(6020, 1920),
      Offset(6205, 1270),
      Offset(6385, 1140),
      Offset(6570, 1000),
      Offset(6940, 1000),
    ],
    curved: true,
    switchNode: 2,
    curveTrim: 160,
  ),
  approaches: [
    RailPath(const [
      Offset(3830, 488),
      Offset(4260, 477),
      Offset(4610, 534),
      Offset(4810, 284),
      Offset(5180, 192),
      Offset(5715, 170),
      Offset(6040, 326),
      Offset(6330, 615),
      Offset(6650, 840),
      Offset(6940, 1000),
    ], curved: true),
    RailPath(const [
      Offset(3835, 830),
      Offset(4220, 808),
      Offset(4470, 794),
      Offset(4740, 1080),
      Offset(4920, 1400),
      Offset(5350, 1548),
      Offset(5700, 1870),
      Offset(6140, 1395),
      Offset(6580, 1220),
      Offset(6940, 1000),
    ], curved: true),
  ],
  pads: const [
    Offset(4086, 534),
    Offset(4226, 758),
    Offset(4530, 659),
    Offset(4510, 781),
    Offset(4760, 410),
    Offset(4745, 884),
    Offset(5100, 239),
    Offset(4990, 1344),
    Offset(5700, 240),
    Offset(5720, 1474),
    Offset(5955, 368),
    Offset(6070, 1335),
    Offset(6220, 625),
    Offset(6340, 1240),
    Offset(6515, 892),
    Offset(6635, 1126),
    Offset(6820, 922),
    Offset(6805, 1069),
    Offset(5120, 81),
    Offset(5105, -103),
    Offset(5415, -154),
    Offset(5775, -37),
    Offset(5050, 1442),
    Offset(5200, 1675),
    Offset(5340, 1940),
    Offset(5690, 2030),
    Offset(5975, 1830),
    Offset(5500, 2020),
    Offset(4410, 755),
  ],
  supplyValue: 72,
  waves: const [
    Wave(0, 'HARROW PURSUIT', [
      (0, Lane.upper, Contact.scout),
      (1, Lane.upper, Contact.scout),
      (2, Lane.lower, Contact.scout),
      (7, Lane.upper, Contact.interceptor),
      (12, Lane.lower, Contact.jammer),
    ]),
    Wave(445, 'CROSSING THREATS', [
      (0, Lane.lower, Contact.interceptor),
      (3, Lane.upper, Contact.scout),
      (4, Lane.upper, Contact.scout),
      (6, Lane.lower, Contact.armor),
      (8, Lane.lower, Contact.scout),
    ]),
    Wave(
      1080,
      'RAVINE PATROL',
      [
        (0, Lane.upper, Contact.jammer),
        (1, Lane.upper, Contact.scout),
        (3, Lane.lower, Contact.interceptor),
        (6, Lane.upper, Contact.armor),
        (7, Lane.upper, Contact.scout),
      ],
      rail: [RailColumn(5, _railArmorColumn, splitAfter: 12)],
      rear: [
        RearColumn(5, Lane.upper, 0, 2),
        RearColumn(9, Lane.lower, 0.72, 2),
      ],
      bypassContacts: [
        (0, Lane.lower, Contact.jammer),
        (1, Lane.lower, Contact.scout),
        (3, Lane.lower, Contact.interceptor),
        (6, Lane.lower, Contact.armor),
        (7, Lane.upper, Contact.scout),
      ],
    ),
    Wave(
      2200,
      'RAVINE CROSSING',
      [
        (0, Lane.lower, Contact.jammer),
        (2, Lane.upper, Contact.armor),
        (3, Lane.upper, Contact.scout),
        (4, Lane.upper, Contact.scout),
        (6, Lane.lower, Contact.scout),
        (9, Lane.upper, Contact.interceptor),
      ],
      rear: [RearColumn(4, Lane.lower, 0, 2)],
      bypassContacts: [
        (0, Lane.lower, Contact.jammer),
        (2, Lane.lower, Contact.armor),
        (3, Lane.lower, Contact.scout),
        (4, Lane.upper, Contact.scout),
        (6, Lane.upper, Contact.scout),
        (9, Lane.lower, Contact.interceptor),
      ],
    ),
    Wave(
      3260,
      'EXCHANGE ASSAULT',
      [
        (0, Lane.upper, Contact.armor),
        (1, Lane.upper, Contact.scout),
        (3, Lane.lower, Contact.jammer),
        (4, Lane.lower, Contact.scout),
        (6, Lane.upper, Contact.scout),
        (8, Lane.lower, Contact.armor),
      ],
      rear: [
        RearColumn(2, Lane.upper, 0, 2),
        RearColumn(5, Lane.lower, 0.55, 2),
      ],
    ),
  ],
  waveEntries: const [
    [0, 0],
    [2, 2],
    [3, 3],
    [6, 6],
    [8, 8],
  ],
  sectors: const [
    ('WEST ABUTMENT', Offset(4470, 337)),
    ('NORTH SPAN', Offset(5430, -247)),
    ('LOW FORD', Offset(5460, 2025)),
    ('EAST ABUTMENT', Offset(6560, 1450)),
  ],
);

final campaignMissions = [switchyard, viaduct, ...expandedMissions];
