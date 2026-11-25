part of 'operation.dart';

// The atlas lists alternative operations at the same station. Both routes in
// a pair end on the same rail coordinate so the train can continue from either.
final expandedMissions = [
  _landscape(
    'salt-causeway',
    'Salt Causeway',
    'Ravine Exchange',
    'Brine Locks',
    0,
    route: [640, 650, 622, 610, 658, 640],
    upper: [350, 442, 478, 492, 462, 640],
    lower: [1010, 841, 785, 804, 877, 640],
    description: 'Cross the flats with sparse hardpoints. Build ahead before the approaches open.',
    sparsity: true,
  ),
  _landscape(
    'freight-belt',
    'Freight Belt',
    'Ravine Exchange',
    'Brine Locks',
    0,
    route: [640, 465, 744, 535, 789, 640],
    upper: [295, 329, 578, 381, 608, 640],
    lower: [984, 736, 903, 803, 945, 640],
    description: 'Secure industrial supplies. Demolition rigs threaten your batteries between loading yards.',
    demolition: true,
    supplies: 84,
  ),
  _landscape(
    'floodworks',
    'Floodworks',
    'Brine Locks',
    'Signal Divide',
    1,
    route: [640, 821, 838, 688, 497, 640],
    upper: [339, 570, 596, 482, 303, 640],
    lower: [967, 1010, 981, 891, 817, 640],
    description: 'Use Weapons power and open the floodgate to slow the lower road. Cover the upper road while it drains.',
    facility: Facility.flood,
  ),
  _landscape(
    'relay-ridge',
    'Relay Ridge',
    'Signal Divide',
    'Kettle Bay',
    2,
    route: [640, 420, 341, 493, 795, 640],
    upper: [286, 254, 185, 321, 563, 640],
    lower: [902, 679, 635, 685, 972, 640],
    description:
        'Bring the ridge relay online in Weapons mode to extend raid warnings.',
    facility: Facility.scan,
  ),
  _landscape(
    'black-tunnel',
    'Black Tunnel',
    'Signal Divide',
    'Kettle Bay',
    2,
    route: [640, 610, 577, 570, 620, 640],
    upper: [345, 415, 432, 387, 375, 640],
    lower: [952, 881, 801, 781, 897, 640],
    description: 'Take the faster tunnel route. Fixed entry markers are visible, but your warnings are shorter.',
    warning: 3,
    velocity: 17.5,
  ),
  _landscape(
    'dry-docks',
    'Dry Docks',
    'Kettle Bay',
    'Divide Junction',
    3,
    route: [640, 799, 1000, 998, 856, 640],
    upper: [405, 461, 739, 749, 636, 640],
    lower: [1050, 1085, 1169, 1152, 1030, 640],
    description: 'Stop to load extra salvage or leave before the next attack. Protect the train while loading.',
    facility: Facility.load,
  ),
  _landscape(
    'long-grade',
    'Long Grade',
    'Divide Junction',
    'Mason Depot',
    4,
    route: [640, 868, 1020, 644, 368, 640],
    upper: [330, 559, 733, 488, 194, 640],
    lower: [924, 1090, 1188, 863, 667, 640],
    description: 'Use Drive to clear the climb. Weapons power slows the train sharply on this grade.',
    coast: 2.7,
    velocity: 16.5,
  ),
  _landscape(
    'cinder-pass',
    'Cinder Pass',
    'Divide Junction',
    'Mason Depot',
    4,
    route: [640, 377, 495, 896, 910, 640],
    upper: [301, 192, 247, 615, 686, 640],
    lower: [958, 706, 770, 1111, 1095, 640],
    description: 'Take a narrow pass with heavier formations that announce themselves early.',
    armor: true,
    warning: 8,
  ),
  _landscape(
    'blackout-terminal',
    'Blackout Terminal',
    'Mason Depot',
    'Aster Approach',
    5,
    route: [640, 837, 658, 395, 474, 640],
    upper: [372, 585, 514, 232, 310, 640],
    lower: [953, 1042, 872, 743, 755, 640],
    description: 'Power the terminal relay to complete the handoff. The train can reach the terminal first.',
    facility: Facility.requiredScan,
    warning: 3,
  ),
  _landscape(
    'aster-station',
    'Aster Station',
    'Aster Approach',
    'Aster Station',
    6,
    route: [640, 464, 499, 735, 748, 640],
    upper: [294, 272, 345, 516, 548, 640],
    lower: [1000, 738, 706, 908, 989, 640],
    description:
        'Dock and hold both approaches while Aster transfers the relay core.',
    armor: true,
    demolition: true,
    transferTime: 14,
  ),
];

Mission _landscape(
  String id,
  String name,
  String from,
  String to,
  int stage, {
  required List<double> route,
  required List<double> upper,
  required List<double> lower,
  required String description,
  Facility? facility,
  bool sparsity = false,
  bool demolition = false,
  bool armor = false,
  int supplies = 72,
  double warning = 5,
  double velocity = 15.2,
  double coast = 4.3,
  double transferTime = 0,
}) {
  const width = 3000.0;
  final west = 6940 + stage * width;
  const xs = [0.0, 440.0, 1040.0, 1610.0, 2310.0, width];
  RailPath line(List<double> ys, {double margin = 0, bool curves = false}) =>
      RailPath([
        for (final (i, y) in ys.indexed)
          Offset(west + xs[i] + (i == 0 ? margin : 0), y + 360),
      ], curved: curves);

  final rail = line(route, curves: true);
  final high = line(upper, margin: -58);
  final low = line(lower, margin: -35);
  final site = facility == null
      ? null
      : facility == Facility.requiredScan
      ? rail.points.last - const Offset(0, 67)
      : Offset(west + 1600, route[3] + 410);
  final pads = <Offset>[
    for (final (i, fraction) in [
      .075,
      .18,
      .32,
      .48,
      .63,
      .77,
      .90,
      .967,
    ].indexed)
      for (final (lane, path) in [high, low].indexed)
        if (!sparsity || i != 2 && i != 5)
          _landscapePad(rail, path, xs, fraction * width, lane.isEven),
  ];
  double marker(double fraction) => rail.total * fraction;
  final raids = [
    const Wave(0, 'ENTRY CONTACT', [
      (0, Lane.upper, Contact.scout),
      (1, Lane.upper, Contact.scout),
      (2, Lane.lower, Contact.scout),
      (7, Lane.lower, Contact.interceptor),
    ]),
    Wave(
      marker(.21),
      'CROSSING PATROL',
      [
        (0, Lane.lower, Contact.interceptor),
        (2, Lane.upper, armor ? Contact.armor : Contact.scout),
        (3, Lane.upper, Contact.scout),
        (5, Lane.lower, Contact.scout),
        (8, Lane.lower, Contact.jammer),
      ],
      rear: const (7, Lane.upper),
    ),
    Wave(marker(.44), 'COLUMN MOVING', [
      (0, Lane.upper, Contact.armor),
      (1, Lane.upper, Contact.scout),
      (2, Lane.upper, Contact.scout),
      (4, Lane.lower, demolition ? Contact.demolition : Contact.jammer),
      (6, Lane.lower, Contact.scout),
      (7, Lane.lower, Contact.scout),
    ]),
    Wave(
      marker(.66),
      'PURSUIT',
      [
        (0, Lane.lower, Contact.armor),
        (2, Lane.lower, Contact.scout),
        (4, Lane.upper, Contact.jammer),
        (5, Lane.upper, Contact.scout),
        (9, Lane.lower, Contact.scout),
      ],
      rear: const (9, Lane.lower),
    ),
    Wave(marker(transferTime > 0 ? 1 : .86), 'TERMINAL ASSAULT', [
      (0, Lane.upper, Contact.armor),
      (1, Lane.upper, Contact.scout),
      (2, Lane.upper, Contact.scout),
      (4, Lane.lower, Contact.jammer),
      (5, Lane.lower, Contact.scout),
      (6, Lane.lower, Contact.scout),
      (9, Lane.lower, Contact.armor),
    ]),
  ];
  return Mission(
    id: id,
    name: name,
    from: from,
    to: to,
    brief: description,
    chart: Rect.fromLTWH(west - 170, 300, width + 350, 1300),
    track: rail,
    approaches: [high, low],
    pads: pads,
    waves: raids,
    waveEntries: const [
      [0, 0],
      [1, 1],
      [2, 2],
      [3, 3],
      [4, 4],
    ],
    supplyStops: [
      for (final f in [.08, .28, .46, .63, .80, .91]) marker(f),
    ],
    supplyValue: supplies,
    warning: warning,
    velocity: velocity,
    coast: coast,
    facility: facility,
    facilityPoint: site,
    transferTime: transferTime,
    sluice: facility == Facility.flood ? site : null,
    sectors: [
      (from.toUpperCase(), rail.sample(marker(.10)).$1 - const Offset(0, 160)),
      (name.toUpperCase(), rail.sample(marker(.50)).$1 - const Offset(0, 160)),
      (to.toUpperCase(), rail.sample(marker(.91)).$1 - const Offset(0, 160)),
    ],
  );
}

Offset _landscapePad(
  RailPath rail,
  RailPath approach,
  List<double> xs,
  double x,
  bool upper,
) {
  final i = xs.indexWhere((node) => node >= x) - 1;
  final t = (x - xs[i]) / (xs[i + 1] - xs[i]);
  final railAt = Offset.lerp(rail.points[i], rail.points[i + 1], t)!;
  final roadAt = Offset.lerp(approach.points[i], approach.points[i + 1], t)!;
  final gap = (roadAt.dy - railAt.dy).abs();
  return railAt + Offset(0, math.min(112, gap * .51) * (upper ? -1 : 1));
}
