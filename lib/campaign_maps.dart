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
    final side = lane == Lane.upper ? -1.0 : 1.0;
    final road = RailPath([
      Offset(math.max(chart.left + 30, merge.dx - 88), merge.dy + side * 118),
      merge + Offset(-36, side * 53),
      ...parent.points.skip(node),
    ]);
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
  const RaidEntrance(this.lane, this.path, this.interceptAfter);
  final Lane lane;
  final RailPath path;
  final double interceptAfter;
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
    Offset(1360, 535),
    Offset(1350, 995),
    Offset(1740, 540),
    Offset(1690, 1040),
    Offset(2230, 530),
    Offset(2360, 934),
    Offset(2790, 660),
    Offset(2780, 842),
    Offset(3290, 635),
    Offset(3290, 849),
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
      rear: (7, Lane.upper),
      rearCount: 4,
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
      rear: (8, Lane.lower),
      rearCount: 4,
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
      rear: (5, Lane.upper),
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
      rear: (9, Lane.upper),
      rearCount: 4,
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
      rear: (6, Lane.lower),
      rearCount: 4,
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
  name: 'Harrow Viaduct',
  from: 'Harrow Junction',
  to: 'Ravine Exchange',
  brief: 'Choose between the exposed high bridge and the longer low crossing. Secure Ravine Exchange.',
  chart: const Rect.fromLTWH(3800, 0, 3320, 1500),
  interceptNode: 1,
  switchNode: 2,
  supplyStops: const [330, 900, 1480, 2150, 2600],
  track: RailPath(
    const [
      _westPortal,
      Offset(4230, 640),
      Offset(4600, 780),
      Offset(4920, 460),
      Offset(5260, 460),
      Offset(5610, 520),
      Offset(5960, 790),
      Offset(6310, 850),
      Offset(6570, 1000),
      Offset(6940, 1000),
    ],
    curved: true,
    switchNode: 2,
  ),
  bypass: RailPath(
    const [
      _westPortal,
      Offset(4230, 640),
      Offset(4600, 780),
      Offset(4900, 1050),
      Offset(5250, 1240),
      Offset(5610, 1080),
      Offset(5960, 790),
      Offset(6310, 850),
      Offset(6570, 1000),
      Offset(6940, 1000),
    ],
    curved: true,
    switchNode: 2,
  ),
  approaches: [
    RailPath(const [
      Offset(3840, 400),
      Offset(4170, 460),
      Offset(4660, 610),
      Offset(5200, 355),
      Offset(5700, 490),
      Offset(6190, 700),
      Offset(6640, 760),
      Offset(6940, 1000),
    ]),
    RailPath(const [
      Offset(3850, 905),
      Offset(4170, 812),
      Offset(4660, 930),
      Offset(5200, 1200),
      Offset(5680, 1160),
      Offset(6210, 1050),
      Offset(6630, 1190),
      Offset(6940, 1000),
    ]),
  ],
  pads: const [
    Offset(4100, 513),
    Offset(4100, 745),
    Offset(4600, 696),
    Offset(4600, 864),
    Offset(5160, 404),
    Offset(5180, 1055),
    Offset(5630, 565),
    Offset(5640, 1015),
    Offset(6120, 752),
    Offset(6165, 968),
    Offset(6560, 839),
    Offset(6550, 1092),
    Offset(6810, 910),
    Offset(6820, 1085),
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
      rear: (8, Lane.lower),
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
      rear: (11, Lane.upper),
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
      rear: (12, Lane.lower),
    ),
    Wave(2540, 'EXCHANGE ASSAULT', [
      (0, Lane.upper, Contact.armor),
      (1, Lane.upper, Contact.scout),
      (3, Lane.lower, Contact.jammer),
      (4, Lane.lower, Contact.scout),
      (6, Lane.upper, Contact.scout),
      (8, Lane.lower, Contact.armor),
    ]),
  ],
  waveEntries: const [
    [0, 0],
    [2, 2],
    [3, 3],
    [5, 5],
    [6, 6],
  ],
  sectors: const [
    ('HARROW JUNCTION', Offset(4200, 300)),
    ('RAVINE CROSSINGS', Offset(5230, 755)),
    ('RAVINE EXCHANGE', Offset(6580, 670)),
  ],
);

final campaignMissions = [switchyard, viaduct, ...expandedMissions];
