part of 'operation.dart';

enum Facility { flood, scan, load, requiredScan }

class Mission {
  Mission({
    required this.id,
    required this.name,
    required this.from,
    required this.to,
    required this.chart,
    required this.track,
    required this.approaches,
    required this.pads,
    required this.waves,
    required this.sectors,
    this.bypass,
    this.switchNode,
    this.routeLabels = const ('Direct line', 'Bypass'),
    this.waveEntries,
    this.sluice,
    this.interceptNode = 2,
    this.supplyStops = const [],
    this.supplyValue = 80,
    this.brief = 'Defend the train and keep the terminal intact.',
    this.warning = 4,
    this.velocity = 15.2,
    this.coast = 4.3,
    this.facility,
    this.facilityPoint,
    this.transferTime = 0,
  });

  final String id, name, from, to;
  final Rect chart;
  final RailPath track;
  final RailPath? bypass;
  final int? switchNode;
  final (String, String) routeLabels;
  final List<RailPath> approaches;
  final List<Offset> pads;
  final List<Wave> waves;
  final List<(String, Offset)> sectors;
  final List<List<int>>? waveEntries;
  final Offset? sluice;
  final int interceptNode;
  final List<double> supplyStops;
  final int supplyValue;
  final String brief;
  final double warning, velocity, coast, transferTime;
  final Facility? facility;
  final Offset? facilityPoint;

  bool get usesSectorRaids => waveEntries != null;
  late final raidEntrances = [
    for (var stage = 0; stage < waves.length; stage++)
      {for (final lane in Lane.values) lane: _entrance(stage, lane)},
  ];

  RaidEntrance _entrance(int stage, Lane lane) {
    final parent = approaches[lane.index];
    final node = waveEntries?[stage][lane.index] ?? 0;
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
  routeLabels: ('Yard main', 'Service loop'),
  name: 'Switchyard',
  brief: 'Defend the train at the crossing and keep an aft gun for the rear raid. Secure Harrow Junction.',
  from: 'Port Kestrel',
  to: 'Harrow Junction',
  chart: const Rect.fromLTWH(0, 0, 4100, 1500),
  switchNode: 3,
  supplyStops: const [350, 1020, 1800, 2500, 3150],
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
      Offset(2540, 615),
      Offset(2880, 760),
      Offset(3330, 760),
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
      Offset(1140, 950),
      Offset(1520, 1130),
      Offset(1900, 1130),
      Offset(2340, 1000),
      Offset(2630, 820),
      Offset(2880, 760),
      Offset(3330, 760),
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
  ],
  supplyValue: 72,
  waves: const [
    Wave(0, 'PORT APPROACH', [
      (0, Lane.upper, Contact.scout),
      (1, Lane.upper, Contact.scout),
      (3, Lane.lower, Contact.scout),
      (4, Lane.lower, Contact.scout),
      (7, Lane.upper, Contact.interceptor),
      (12, Lane.lower, Contact.jammer),
    ]),
    Wave(
      515,
      'JUNCTION SKIRMISH',
      [
        (0, Lane.upper, Contact.interceptor),
        (2, Lane.lower, Contact.armor),
        (3, Lane.lower, Contact.scout),
        (4, Lane.lower, Contact.scout),
        (7, Lane.upper, Contact.scout),
        (11, Lane.upper, Contact.scout),
      ],
      rear: [RearColumn(4, Lane.upper, 0, 2), RearColumn(7, Lane.lower, 1, 2)],
    ),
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
      1830,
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
      rear: [
        RearColumn(3, Lane.upper, 0, 2),
        RearColumn(6, Lane.lower, 0.48, 2),
        RearColumn(8, Lane.upper, 0.96, 1),
      ],
    ),
    Wave(
      2600,
      'HARROW APPROACH',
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
      3270,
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
    ('HARROW JUNCTION', Offset(3450, 390)),
  ],
);

final viaduct = Mission(
  id: 'viaduct',
  routeLabels: ('North Span', 'Low Ford'),
  name: 'Harrow Viaduct',
  from: 'Harrow Junction',
  to: 'Ravine Exchange',
  brief: 'Commit to the short North Span or follow the river down to Low Ford. Build on the banks and cover the shared exit above Ravine Exchange.',
  chart: const Rect.fromLTRB(3770, -160, 7140, 1765),
  interceptNode: 1,
  switchNode: 2,
  supplyStops: const [330, 905, 1480, 2150, 2690, 3120],
  track: RailPath(
    const [
      _westPortal,
      Offset(4250, 640),
      Offset(4620, 703),
      Offset(4850, 446),
      Offset(5110, 322),
      Offset(5710, 322),
      Offset(5970, 439),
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
      Offset(4250, 640),
      Offset(4620, 703),
      Offset(4840, 989),
      Offset(5000, 1245),
      Offset(5280, 1390),
      Offset(5700, 1390),
      Offset(6080, 1260),
      Offset(6330, 1155),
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
      Offset(4530, 851),
      Offset(4740, 1080),
      Offset(4920, 1400),
      Offset(5350, 1548),
      Offset(5820, 1540),
      Offset(6140, 1395),
      Offset(6580, 1220),
      Offset(6940, 1000),
    ], curved: true),
  ],
  pads: const [
    Offset(4086, 534),
    Offset(4100, 747),
    Offset(4530, 608),
    Offset(4510, 781),
    Offset(4760, 410),
    Offset(4780, 970),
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
    Wave(
      445,
      'CROSSING THREATS',
      [
        (0, Lane.lower, Contact.interceptor),
        (3, Lane.upper, Contact.scout),
        (4, Lane.upper, Contact.scout),
        (6, Lane.lower, Contact.armor),
        (8, Lane.lower, Contact.scout),
      ],
      rear: [RearColumn(4, Lane.lower, 0, 2), RearColumn(8, Lane.upper, 1, 2)],
    ),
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
      1750,
      'EXCHANGE APPROACH',
      [
        (0, Lane.lower, Contact.jammer),
        (2, Lane.upper, Contact.armor),
        (3, Lane.upper, Contact.scout),
        (4, Lane.upper, Contact.scout),
        (6, Lane.lower, Contact.scout),
        (9, Lane.upper, Contact.interceptor),
      ],
      rear: [
        RearColumn(4, Lane.lower, 0, 2),
        RearColumn(8, Lane.upper, 0.48, 1),
        RearColumn(10, Lane.lower, 0.9, 1),
      ],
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
      2540,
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
    ('NORTH SPAN', Offset(5480, 71)),
    ('LOW FORD', Offset(5460, 1680)),
    ('RAVINE EXCHANGE', Offset(6500, 1480)),
  ],
);

final campaignMissions = [switchyard, viaduct, ...expandedMissions];
