part of 'console_map.dart';

typedef _Relief = (
  double x,
  double y,
  double length,
  double width,
  double angle,
  double altitude,
);

const _missionRelief = <String, List<_Relief>>{
  'switchyard': [(620, -210, 430, 92, .08, 4), (2380, 150, 380, 88, .26, 5)],
  'viaduct': [(940, -350, 560, 110, 1.32, 9), (1760, 870, 490, 122, 1.48, 8)],
  'salt-causeway': [
    (375, 15, 160, 95, -.08, 3),
    (1180, -754, 190, 82, .11, 3),
    (2030, -736, 168, 80, .14, 3),
    (2640, 10, 195, 94, -.14, 3),
  ],
  'freight-belt': [
    (1430, -736, 365, 55, .03, 3),
    (2410, 436, 470, 62, -.11, 3),
  ],
  'floodworks': [(1930, -465, 550, 118, .18, 7), (1200, 360, 510, 62, .02, 3)],
  'relay-ridge': [
    (1240, -500, 590, 168, -.22, 10),
    (644, 316, 370, 119, .12, 5),
  ],
  'black-tunnel': [
    (1160, -49, 1050, 410, -.08, 11),
    (2800, 356, 270, 85, .50, 5),
  ],
  'dry-docks': [(1100, -366, 560, 66, .01, 3), (2340, -287, 510, 125, .30, 4)],
  'long-grade': [
    (1010, -110, 510, 106, 1.11, 9),
    (1610, -725, 655, 131, -.21, 11),
    (2590, -195, 376, 90, 1.08, 7),
  ],
  'cinder-pass': [
    (842, -339, 440, 90, .43, 9),
    (1800, 252, 474, 96, -.39, 8),
    (2280, -362, 350, 104, .1, 6),
  ],
  'blackout-terminal': [
    (954, -445, 390, 107, -.18, 5),
    (1980, 370, 430, 67, .07, 3),
  ],
  'aster-station': [
    (1060, 570, 460, 110, .15, 6),
    (1520, -420, 420, 108, .35, 5),
  ],
  'icebreak-narrows': [
    (770, -472, 310, 125, -.86, 8),
    (1200, -658, 278, 120, 1.14, 8),
    (2550, -392, 412, 89, -.07, 5),
  ],
  'polar-switchbacks': [
    (980, -1080, 600, 128, -.05, 12),
    (720, -745, 465, 160, 1.27, 10),
    (1830, -662, 570, 189, .55, 8),
  ],
  'whalebone-shelf': [
    (1270, 625, 610, 148, -.27, 9),
    (1590, -594, 579, 160, .14, 8),
  ],
  'meridian-icefield': [
    (510, -175, 510, 65, .02, 3),
    (1390, 375, 381, 83, .14, 4),
    (2570, -305, 360, 91, -.08, 5),
  ],
  'saffron-estuary': [
    (740, -340, 203, 113, -.3, 5),
    (1370, -55, 232, 95, 1.34, 5),
    (1960, 482, 266, 133, -.16, 5),
  ],
  'monsoon-spiral': [
    (955, -410, 527, 153, .18, 5),
    (1835, 331, 395, 103, -.77, 5),
    (1380, 148, 309, 96, -.22, 5),
  ],
  'red-mesa-escarpment': [
    (980, -305, 406, 124, .02, 7),
    (1540, -545, 450, 135, .03, 10),
    (2170, -814, 480, 154, .07, 12),
  ],
  'gale-strait': [
    (875, 360, 360, 142, .12, 10),
    (1990, -399, 451, 136, .14, 9),
  ],
  'homeward-junction': [
    (806, -322, 332, 100, -.18, 5),
    (1620, 484, 485, 125, .2, 7),
    (2430, -444, 445, 86, -.11, 5),
  ],
};

// Cartographic marks use mission-local coordinates, so alternative routes
// can share a campaign station without sharing its tactical chart.
class _ChartTerrain {
  _ChartTerrain(this.canvas, this.mission) {
    canvas.scale(mission.longitudinalScale, 1);
    final at = mission.authoredTrack.points.first;
    canvas.translate(at.dx, at.dy);
    origin = at;
  }

  final Canvas canvas;
  final Mission mission;
  late final Offset origin;
  final _random = math.Random(71);

  void paint() {
    switch (mission.id) {
      case 'saltland':
        _saltland();
      case 'switchyard':
        _switchyard();
      case 'viaduct':
        _harrow();
      case 'salt-causeway':
        _causeway();
      case 'freight-belt':
        _freight();
      case 'floodworks':
        _flood();
      case 'relay-ridge':
        _ridge();
      case 'black-tunnel':
        _tunnel();
      case 'dry-docks':
        _docks();
      case 'long-grade':
        _grade();
      case 'cinder-pass':
        _cinder();
      case 'blackout-terminal':
        _blackout();
      case 'icebreak-narrows':
        _icebreak();
      case 'polar-switchbacks':
        _polar();
      case 'whalebone-shelf':
        _whalebone();
      case 'meridian-icefield':
        _meridian();
      case 'saffron-estuary':
        _estuary();
      case 'monsoon-spiral':
        _monsoon();
      case 'red-mesa-escarpment':
        _mesa();
      case 'gale-strait':
        _gale();
      case 'homeward-junction':
        _homeward();
      case 'aster-station':
        _aster();
    }
  }

  Path _shape(List<(double, double)> points, {bool closed = true}) =>
      Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], closed);

  Paint _stroke(Color color, [double width = 2]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round
    ..color = color
    ..strokeWidth = width;

  void _line(List<(double, double)> points, Color ink, [double width = 2]) =>
      canvas.drawPath(_shape(points, closed: false), _stroke(ink, width));

  void _area(List<(double, double)> points, Color fill, Color edge) {
    final shape = _shape(points);
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(shape, _stroke(edge));
  }

  void _box(double x, double y, double w, double h, Color fill, Color edge) {
    final bounds = Rect.fromLTWH(x, y, w, h);
    canvas.drawRect(bounds, Paint()..color = fill);
    canvas.drawRect(bounds, _stroke(edge));
  }

  void _yard(double x, double y, double width, double height, Color tone) {
    _box(x, y, width, height, Color.lerp(tone, voidColor, .72)!, tone);
    final pen = _stroke(tone.withValues(alpha: .7));
    for (var left = x + 20; left < x + width - 46; left += 66) {
      final bay = Rect.fromLTWH(left, y + 11, 46, height - 22);
      canvas.drawRect(bay, pen);
      canvas.drawLine(bay.centerLeft, bay.centerRight, pen);
    }
  }

  void _sidings(double start, double end, double base, List<double> tracks) {
    final rail = mission.authoredTrack;
    final (entryWorld, entryHeading) = rail.nearestPose(
      origin + Offset(start, base),
    );
    final (exitWorld, exitHeading) = rail.nearestPose(
      origin + Offset(end, base),
    );
    final entry = entryWorld - origin;
    final exit = exitWorld - origin;
    for (final track in tracks) {
      final fan = RailPath([
        entry,
        entry + Offset.fromDirection(entryHeading, 44),
        Offset(start + 136, track),
        Offset(end - 102, track),
        exit - Offset.fromDirection(exitHeading, 38),
        exit,
      ], curved: true);
      final line = fan.alignment();
      canvas.drawPath(line, _stroke(const Color(0xff222a2e), 9));
      canvas.drawPath(line, _stroke(const Color(0xff53616a), 2.4));
    }
  }

  void _strata(
    Offset center,
    double width,
    double height,
    Color hue,
    int rings,
  ) {
    final wobble = [
      for (var i = 0; i < 28; i++) .85 + _random.nextDouble() * .26,
    ];
    for (var ring = rings; ring >= 1; ring--) {
      final fraction = ring / rings;
      final points = [
        for (final (index, radius) in wobble.indexed)
          center +
              Offset(
                    math.cos(index * math.pi / 14) * width,
                    math.sin(index * math.pi / 14) * height,
                  ) *
                  (radius * fraction),
      ];
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(
        path,
        Paint()..color = hue.withValues(alpha: ring == rings ? .18 : .045),
      );
      canvas.drawPath(path, _stroke(hue.withValues(alpha: .43), 2.8));
    }
  }

  void _water(List<(double, double)> points, Color water, Color bank) {
    _area(points, water, bank);
    final cover = _shape(points);
    final bounds = cover.getBounds();
    canvas.save();
    canvas.clipPath(cover);
    final ripple = _stroke(bank.withValues(alpha: .42), 1.5);
    for (var y = bounds.top + 28; y < bounds.bottom; y += 31) {
      for (var x = bounds.left + 12; x < bounds.right; x += 117) {
        final start = x + _random.nextDouble() * 68;
        canvas.drawLine(
          Offset(start, y),
          Offset(start + 16 + _random.nextDouble() * 49, y),
          ripple,
        );
      }
    }
    canvas.restore();
  }

  void _deck(
    Path within,
    RailPath track,
    Color structure, {
    bool truss = true,
  }) {
    canvas.save();
    canvas.clipPath(within);
    canvas.translate(-origin.dx, -origin.dy);
    final rail = track.alignment();
    canvas.drawPath(rail, _stroke(const Color(0xff06090c), 70));
    canvas.drawPath(rail, _stroke(structure, truss ? 58 : 46));
    canvas.drawPath(rail, _stroke(const Color(0xff152027), truss ? 46 : 36));
    for (var d = 16.0; d < track.total; d += truss ? 43 : 25) {
      final (point, heading) = track.sample(d);
      final across = Offset.fromDirection(
        heading + math.pi / 2,
        truss ? 39 : 28,
      );
      final along = Offset.fromDirection(heading, truss ? 13 : 7);
      canvas.drawLine(
        point - across - along,
        point + across + along,
        _stroke(structure, truss ? 5 : 3),
      );
    }
    canvas.restore();
  }

  void _saltland() {
    const slate = Color(0xff3c4850);
    const shale = Color(0xff3b4231);
    _strata(const Offset(443, -227), 275, 129, shale, 6);
    _strata(const Offset(805, -291), 238, 118, shale, 5);
    _strata(const Offset(957, 236), 171, 102, shale, 5);
    _water(
      const [
        (-95, 207),
        (52, 183),
        (234, 150),
        (404, 190),
        (535, 178),
        (659, 122),
        (709, 203),
        (591, 251),
        (309, 292),
        (121, 255),
        (-95, 303),
      ],
      const Color(0xff0a1822),
      const Color(0xff284650),
    );
    _yard(18, -46, 130, 34, slate);
    _yard(185, 32, 101, 38, slate);
    _line(const [(371, -114), (535, -144), (681, -134)], shale, 4);
    _line(const [(511, 66), (618, 109), (707, 108)], slate, 4);
    _box(1061, -119, 107, 55, const Color(0xff12191d), slate);
    _box(1061, 62, 107, 55, const Color(0xff12191d), slate);
  }

  void _switchyard() {
    const steel = Color(0xff424d53);
    const pavement = Color(0xff171718);
    const apronEdge = Color(0xff404043);
    _area(
      const [
        (10, -103),
        (390, -103),
        (615, -221),
        (970, -294),
        (1645, -294),
        (1990, -214),
        (2080, -95),
        (1840, 67),
        (800, 73),
        (373, 129),
        (10, 129),
      ],
      pavement,
      apronEdge,
    );
    _sidings(4, 319, 0, const [62, 103]);
    _sidings(1060, 1705, -450, const [-385, -315, -245]);
    for (final x in [675.0, 870.0, 1065.0, 1260.0, 1455.0, 1650.0]) {
      _yard(x, -201, 139, 49, steel);
      _line([(x - 12, -216), (x + 151, -216)], apronEdge, 1.6);
    }
    _yard(34, 161, 275, 65, steel);
    _yard(1715, -485, 291, 67, steel);
    _yard(1395, 325, 301, 65, steel);
    _strata(const Offset(2052, 347), 405, 136, const Color(0xff404845), 6);
    _yard(2170, -153, 380, 81, steel);
    _area(
      const [
        (2355, 45),
        (2530, 30),
        (2700, 194),
        (3090, 116),
        (3220, 242),
        (2990, 460),
        (2550, 485),
        (2355, 306),
      ],
      pavement,
      apronEdge,
    );
    _yard(2575, 239, 292, 69, steel);
    _yard(2605, 311, 267, 55, steel);
    _sidings(2828, 3420, -165, const [-107, -61]);
    _yard(3028, -411, 212, 62, steel);
    _yard(3448, -157, 299, 103, steel);
  }

  void _harrow() {
    const rock = Color(0xff345564);
    _strata(const Offset(231, -309), 341, 138, rock, 7);
    _strata(const Offset(394, 266), 392, 114, rock, 7);
    _line(const [(12, -207), (195, -193), (429, -124), (584, -108)], rock, 4);
    _strata(const Offset(1120, -435), 359, 211, rock, 8);
    _strata(const Offset(1020, 391), 325, 203, rock, 8);
    _strata(const Offset(1830, 319), 267, 233, rock, 8);
    _strata(const Offset(1990, -495), 440, 245, rock, 7);
    _strata(const Offset(2680, 344), 447, 205, const Color(0xff3d534e), 7);
    const river = <(double, double)>[
      (1300, -1000),
      (1372, -650),
      (1380, -466),
      (1347, -306),
      (1270, -95),
      (1240, 135),
      (1260, 308),
      (1334, 500),
      (1365, 723),
      (1290, 1670),
      (1555, 1710),
      (1638, 805),
      (1616, 600),
      (1545, 432),
      (1464, 174),
      (1480, -47),
      (1568, -291),
      (1610, -538),
      (1582, -764),
      (1577, -1000),
    ];
    _water(river, const Color(0xff111b20), const Color(0xff5d747c));
    _line(
      const [
        (1234, -625),
        (1272, -447),
        (1244, -244),
        (1166, -44),
        (1135, 147),
        (1177, 361),
        (1252, 614),
      ],
      rock,
      2.8,
    );
    _line(
      const [
        (1652, -601),
        (1670, -402),
        (1637, -217),
        (1564, 4),
        (1565, 187),
        (1656, 453),
        (1728, 616),
      ],
      rock,
      2.8,
    );
    final crossing = _shape(river);
    _deck(crossing, mission.authoredTrack, const Color(0xff678892));
    _deck(
      crossing,
      mission.authoredBypass!,
      const Color(0xff766c57),
      truss: false,
    );
    for (final road in mission.authoredApproaches) {
      canvas.save();
      canvas.clipPath(crossing);
      canvas.translate(-origin.dx, -origin.dy);
      final alignment = road.alignment();
      canvas.drawPath(alignment, _stroke(const Color(0xff2f4049), 29));
      canvas.drawPath(alignment, _stroke(const Color(0xff192830), 24));
      canvas.restore();
    }
    _box(1175, -344, 79, 51, const Color(0xff152127), rock);
    _box(1778, -344, 79, 51, const Color(0xff152127), rock);
    _strata(const Offset(1045, 1198), 213, 232, rock, 7);
    _strata(const Offset(2020, 1310), 295, 174, rock, 6);
    _yard(2862, 233, 196, 52, rock);
  }

  void _causeway() {
    const salt = Color(0xff82918a);
    const water = Color(0xff263a3b);
    const shore = Color(0xff52685e);
    const basin = <(double, double)>[
      (32, -220),
      (540, -394),
      (937, -991),
      (2120, -1030),
      (2710, -592),
      (3070, -152),
      (2820, 281),
      (1860, 305),
      (1010, 378),
      (510, 278),
      (10, 198),
    ];
    _water(basin, water, shore);
    for (final (x, y, w, h) in const [
      (375.0, 15.0, 208.0, 174.0),
      (1180.0, -754.0, 239.0, 152.0),
      (2030.0, -736.0, 189.0, 143.0),
      (2640.0, 10.0, 230.0, 152.0),
    ]) {
      _area(
        [
          (x - w, y - h * .35),
          (x - w * .36, y - h),
          (x + w * .74, y - h * .68),
          (x + w, y + h * .18),
          (x + w * .27, y + h),
          (x - w * .68, y + h * .63),
        ],
        const Color(0xff42473e),
        salt,
      );
      _line([(x - 68, y + 37), (x - 20, y + 53), (x + 71, y + 35)], shore);
    }
    _deck(_shape(basin), mission.authoredTrack, salt, truss: false);
  }

  void _freight() {
    const steel = Color(0xff68717a);
    const roof = Color(0xff292834);
    for (final (x, y, w, h) in const [
      (540.0, 110.0, 570.0, 244.0),
      (1345.0, -610.0, 653.0, 265.0),
      (2180.0, 36.0, 650.0, 246.0),
    ]) {
      _yard(x, y, w, h, steel);
      for (var i = 0; i < 3; i++) {
        _box(x + 66 + i * 139, y + 22, 108, 47, roof, steel);
        _line([(x + 71 + i * 139, y + 53), (x + 169 + i * 139, y + 53)], steel);
      }
    }
    _sidings(580, 1060, 250, [215, 282, 322]);
    _sidings(1380, 1950, -515, [-550, -475, -423]);
    _sidings(2200, 2740, 160, [102, 195, 239]);
  }

  void _flood() {
    const levee = Color(0xff42696b);
    _water(
      const [
        (-160, -310),
        (478, -310),
        (478, -188),
        (293, -188),
        (293, -211),
        (-160, -211),
      ],
      const Color(0xff0b2023),
      levee,
    );
    for (final x in [15.0, 132.0, 270.0, 394.0]) {
      _line([(x, -305), (x, -219)], levee, 6);
    }
    _water(
      const [
        (521, 444),
        (649, 431),
        (907, 461),
        (1121, 418),
        (1288, 390),
        (1510, 327),
        (1665, 282),
        (1880, 36),
        (1980, 30),
        (2082, 106),
        (1922, 247),
        (1706, 530),
        (1441, 663),
        (1090, 660),
        (716, 727),
      ],
      const Color(0xff0c292b),
      levee,
    );
    for (final x in [678.0, 862.0, 1050.0, 1225.0]) {
      _box(x, 452, 114, 139, const Color(0xff10272a), levee);
      _line([(x + 18, 467), (x + 18, 570), (x + 96, 570)], levee);
    }
    _line(const [(926, 294), (1310, 287), (1460, 261), (1702, 110)], levee, 10);
    _yard(1195, 173, 191, 53, levee);
    _box(1560, 340, 90, 80, const Color(0xff172628), levee);
    _line(const [(1020, 482), (1270, 601), (1465, 584)], levee, 4);
    _sidings(1960, 2390, -225, const [-174, -125]);
    _strata(const Offset(2053, -511), 346, 146, const Color(0xff42585b), 6);
  }

  void _mast(double x, double y, Color ink) {
    final point = Offset(x, y);
    for (final radius in [46.0, 74.0, 106.0, 142.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: point, radius: radius),
        -.38,
        math.pi * 1.65,
        false,
        _stroke(ink, 2.2),
      );
    }
    _line(
      [(x - 23, y + 27), (x, y - 31), (x + 23, y + 27), (x - 23, y + 27)],
      ink,
      3,
    );
  }

  void _ridge() {
    const moss = Color(0xff526647);
    _strata(const Offset(55, -267), 390, 150, moss, 7);
    _strata(const Offset(270, 229), 310, 104, moss, 6);
    _strata(const Offset(1120, -678), 741, 160, moss, 8);
    _strata(const Offset(1611, -602), 550, 151, moss, 7);
    _strata(const Offset(1147, -221), 454, 187, moss, 8);
    _strata(const Offset(2015, -401), 374, 82, moss, 5);
    _strata(const Offset(2290, 240), 431, 176, moss, 7);
    _yard(1094, -462, 89, 50, moss);
    _mast(1325, -664, const Color(0xff6e8262));
    _line(
      const [(575, -305), (791, -561), (1024, -604), (1160, -602)],
      moss,
      3,
    );
  }

  void _tunnel() {
    const ridge = Color(0xff42465d);
    _strata(const Offset(579, -263), 509, 153, ridge, 7);
    _strata(const Offset(360, 321), 410, 155, ridge, 6);
    _line(const [(33, 42), (380, 42), (636, 117)], ridge, 3);
    _box(269, -77, 65, 49, const Color(0xff161b26), ridge);
    _strata(const Offset(1440, 43), 828, 389, ridge, 9);
    _strata(const Offset(1465, -37), 503, 233, ridge, 6);
    final bore = mission.authoredTrack.alignment(
      from: mission.authoredTrack.lengths[2],
      to: mission.authoredTrack.lengths[3] - 82,
    );
    canvas.save();
    canvas.translate(-origin.dx, -origin.dy);
    canvas.drawPath(bore, _stroke(const Color(0xff60667b), 84));
    canvas.drawPath(bore, _stroke(const Color(0xff080d16), 76));
    canvas.restore();
    _strata(const Offset(2670, 397), 190, 140, ridge, 6);
    _yard(2480, 639, 335, 58, ridge);
    for (final x in [790.0, 2180.0]) {
      _box(x - 16, 26, 32, 114, const Color(0xff232939), ridge);
      _line([(x - 27, 30), (x - 27, 135)], const Color(0xff78788c), 5);
    }
    for (final (x, y) in const [
      (1150.0, 130.0),
      (1600.0, 38.0),
      (2090.0, 140.0),
    ]) {
      _box(
        x - 47,
        y - 24,
        94,
        48,
        const Color(0xff131925),
        const Color(0xff666b87),
      );
    }
  }

  void _docks() {
    const quay = Color(0xff427583);
    _water(
      const [
        (-180, 224),
        (298, 252),
        (653, 636),
        (836, 682),
        (987, 685),
        (987, 832),
        (1190, 832),
        (1190, 703),
        (1490, 708),
        (1490, 805),
        (1690, 805),
        (1690, 702),
        (1950, 647),
        (2430, 460),
        (2795, 352),
        (3250, 427),
        (3250, 1008),
        (-180, 1008),
      ],
      const Color(0xff0d222e),
      quay,
    );
    _line(
      const [(719, 619), (1080, 668), (1720, 660), (2150, 502), (2445, 422)],
      quay,
      7,
    );
    _yard(1034, 380, 282, 51, quay);
    _yard(1390, 485, 266, 61, quay);
    _yard(1995, 213, 304, 46, quay);
    for (final x in [1106.0, 1375.0, 1670.0, 2045.0]) {
      _box(x - 17, 574, 34, 34, const Color(0xff14252b), quay);
      _line([(x, 591), (x + 58, 651), (x + 58, 685)], quay, 4);
      canvas.drawCircle(Offset(x + 58, 685), 7, _stroke(quay));
    }
    _yard(1332, 674, 96, 78, quay);
    _line(const [(1240, 812), (1480, 846), (1675, 800), (1825, 715)], quay, 5);
  }

  void _grade() {
    const granite = Color(0xff52576a);
    _strata(const Offset(142, -312), 325, 161, granite, 8);
    _line(const [(-137, 61), (281, 62), (535, 195), (687, 302)], granite, 3.8);
    _line(const [(-137, 85), (265, 87), (510, 205), (657, 310)], granite, 2);
    _strata(const Offset(1091, -371), 357, 260, granite, 10);
    _strata(const Offset(1688, 130), 174, 235, granite, 9);
    _strata(const Offset(2035, -665), 547, 157, granite, 8);
    _strata(const Offset(2180, 285), 463, 283, granite, 9);
    _strata(const Offset(575, 490), 343, 227, granite, 7);
    _line(
      const [(856, 196), (1120, 194), (1270, 177), (1350, 110)],
      granite,
      4,
    );
    _line(
      const [(1079, -103), (1255, -211), (1370, -362), (1600, -557)],
      granite,
      4,
    );
    _line(
      const [(957, -526), (1140, -668), (1450, -749), (1720, -737)],
      granite,
      3.5,
    );
    _yard(1716, -560, 230, 45, granite);
    for (final (x, y) in const [
      (384.0, 73.0),
      (1290.0, 382.0),
      (1900.0, -556.0),
    ]) {
      _line([(x - 16, y + 12), (x, y - 5), (x + 16, y + 12)], granite, 3);
      _line([(x - 16, y + 25), (x, y + 8), (x + 16, y + 25)], granite, 3);
    }
  }

  void _cinder() {
    const basalt = Color(0xff685044);
    _strata(const Offset(138, 287), 321, 159, basalt, 7);
    _strata(const Offset(115, -234), 270, 93, basalt, 6);
    _line(const [(-108, 148), (165, 133), (267, 112), (412, 16)], basalt, 4);
    _strata(const Offset(663, -584), 318, 204, basalt, 8);
    _strata(const Offset(1060, 179), 342, 269, basalt, 9);
    _strata(const Offset(1580, -342), 289, 170, basalt, 7);
    _strata(const Offset(2020, -124), 464, 149, basalt, 7);
    _area(
      const [
        (1637, 484),
        (1915, 386),
        (2140, 419),
        (2460, 423),
        (2720, 575),
        (2060, 620),
      ],
      const Color(0xff211914),
      basalt,
    );
    for (var stripe = 0; stripe < 7; stripe++) {
      final y = 440.0 + stripe * 15;
      _line(
        [(1794, y), (1980, y - 19), (2280, y + 15), (2490, y + 46)],
        basalt,
        1.15,
      );
    }
    _line(
      const [(1130, -391), (1356, -275), (1578, -45)],
      const Color(0xff7a543e),
      4,
    );
    _line(
      const [(1111, 19), (1260, 122), (1405, 335)],
      const Color(0xff7a543e),
      4,
    );
  }

  void _blackout() {
    const service = Color(0xff524c42);
    _yard(-24, -115, 148, 54, service);
    _yard(298, 140, 209, 81, service);
    _line(
      const [(-135, -189), (432, -189), (578, -351), (810, -359)],
      service,
      4,
    );
    for (final x in [32.0, 105.0, 178.0, 251.0, 324.0]) {
      _box(x, -205, 7, 27, const Color(0xff221f19), service);
    }
    _strata(const Offset(944, -480), 416, 139, const Color(0xff4d5156), 6);
    _yard(620, -210, 416, 72, service);
    _yard(1235, -384, 270, 76, service);
    _yard(1775, 405, 258, 84, service);
    _yard(1740, 598, 351, 58, service);
    _sidings(1969, 2577, 480, const [320, 369, 452, 515]);
    for (final y in [339.0, 429.0, 478.0]) {
      _box(2110, y, 332, 24, const Color(0xff1f1b18), service);
    }
    final cabling = [
      (2140.0, 291.0),
      (2490.0, 291.0),
      (2602.0, 131.0),
      (2602.0, -56.0),
      (2815.0, -56.0),
    ];
    _line(cabling, const Color(0xff756148), 3);
    _mast(2815, -49, const Color(0xff7b6750));
  }

  void _icebreak() {
    const bank = Color(0xff76949c);
    const inlet = <(double, double)>[
      (583, -982),
      (975, -925),
      (1180, -435),
      (1220, -38),
      (1510, 25),
      (1715, -184),
      (1730, -913),
      (2130, -925),
      (2240, -407),
      (2040, 204),
      (1560, 403),
      (1210, 232),
      (878, -55),
    ];
    _water(inlet, const Color(0xff243a46), bank);
    _deck(_shape(inlet), mission.authoredTrack, bank, truss: false);
    _yard(2450, -348, 350, 135, bank);
    _line(const [(708, -802), (974, -246), (1044, 30)], bank, 3);
  }

  void _polar() {
    const stone = Color(0xff7f8c9c);
    _area(
      const [
        (455, -1225),
        (1590, -1225),
        (1770, -970),
        (2050, -815),
        (1720, -471),
        (1240, -356),
        (650, -471),
        (450, -737),
      ],
      const Color(0xff232a36),
      stone,
    );
    for (final (x, y) in const [
      (559.0, -296.0),
      (730.0, -690.0),
      (955.0, -1040.0),
    ]) {
      _yard(x, y, 196, 63, stone);
      _line([(x - 24, y + 78), (x + 117, y + 70), (x + 227, y + 73)], stone, 2);
    }
    _mast(1125, -1010, stone);
  }

  void _whalebone() {
    const stone = Color(0xff9c9280);
    _area(
      const [
        (485, 862),
        (732, 606),
        (1108, 667),
        (1510, 572),
        (1764, 369),
        (1740, -138),
        (2040, -38),
        (2330, 276),
        (2290, 740),
        (1910, 862),
      ],
      const Color(0xff272a2b),
      stone,
    );
    for (var step = 0; step < 6; step++) {
      final offset = step * 26.0;
      _line([
        (620, 805 + offset),
        (1140, 729 + offset),
        (1590, 661 + offset),
        (1870, 435 + offset),
        (1870, -36),
      ], stone.withValues(alpha: .48));
    }
    _yard(2710, -135, 237, 218, stone);
  }

  void _meridian() {
    const ice = Color(0xff8babb2);
    const cut = <(double, double)>[
      (895, 445),
      (1117, 334),
      (1300, 372),
      (1470, 585),
      (1897, 550),
      (2150, 351),
      (2099, 635),
      (1710, 783),
      (1170, 678),
    ];
    _area(
      const [
        (155, -356),
        (1588, -405),
        (1860, -180),
        (1475, 170),
        (1020, 187),
        (595, 154),
        (180, 96),
      ],
      const Color(0xff243541),
      ice,
    );
    _water(cut, const Color(0xff183641), ice);
    _deck(_shape(cut), mission.authoredTrack, ice, truss: false);
    _box(1503, 328, 64, 43, const Color(0xff53656b), ice);
    _yard(2440, -301, 315, 148, ice);
  }

  void _estuary() {
    const bank = Color(0xff9b9665);
    _water(
      const [
        (411, -535),
        (1100, -802),
        (1740, -730),
        (2120, -422),
        (2720, -70),
        (2470, 517),
        (1990, 749),
        (1280, 701),
        (716, 325),
      ],
      const Color(0xff253835),
      bank,
    );
    for (final (x, y) in const [
      (820.0, -391.0),
      (1396.0, 161.0),
      (1950.0, 467.0),
    ]) {
      _area(
        [
          (x - 240, y - 132),
          (x + 173, y - 155),
          (x + 250, y - 20),
          (x + 201, y + 115),
          (x - 83, y + 170),
          (x - 221, y + 92),
        ],
        const Color(0xff3b392b),
        bank,
      );
    }
    _yard(1405, 431, 193, 93, bank);
    _line(const [(1472, 467), (1665, 477), (1725, 551)], bank, 4);
  }

  void _monsoon() {
    const moss = Color(0xff708a65);
    _water(
      const [
        (762, -64),
        (903, -355),
        (1500, -368),
        (1701, -164),
        (1690, 125),
        (1480, 373),
        (1080, 428),
        (823, 269),
      ],
      const Color(0xff173335),
      moss,
    );
    _area(
      const [
        (918, 63),
        (1090, -70),
        (1350, -54),
        (1480, 92),
        (1370, 232),
        (1110, 270),
        (950, 198),
      ],
      const Color(0xff384138),
      moss,
    );
    _yard(1260, 25, 342, 110, moss);
    _line(
      const [
        (612, -434),
        (1120, -568),
        (1660, -511),
        (1882, -278),
        (2038, 208),
        (1640, 668),
        (1000, 545),
      ],
      moss,
      3,
    );
  }

  void _mesa() {
    const sandstone = Color(0xff9d6651);
    for (final (x, y, w) in const [
      (701.0, -314.0, 530.0),
      (1224.0, -590.0, 610.0),
      (1791.0, -859.0, 654.0),
    ]) {
      _area(
        [
          (x - 115, y - 93),
          (x + w - 157, y - 177),
          (x + w, y - 78),
          (x + w - 41, y + 136),
          (x + 7, y + 146),
        ],
        const Color(0xff3c2823),
        sandstone,
      );
      _line([(x - 31, y + 47), (x + w - 31, y + 31)], sandstone, 3);
    }
    _yard(2675, -105, 234, 209, sandstone);
  }

  void _gale() {
    const basalt = Color(0xff737c77);
    const strait = <(double, double)>[
      (475, -679),
      (1377, -700),
      (1600, -473),
      (1480, -102),
      (1500, 220),
      (1850, 609),
      (1030, 606),
      (960, 260),
      (1131, 96),
      (960, -316),
    ];
    _water(strait, const Color(0xff213945), basalt);
    _area(
      const [
        (640, 390),
        (775, 258),
        (1160, 215),
        (1310, 353),
        (1150, 500),
        (768, 520),
      ],
      const Color(0xff353c38),
      basalt,
    );
    _area(
      const [
        (1514, -419),
        (1710, -579),
        (2260, -586),
        (2381, -401),
        (2240, -290),
        (1610, -305),
      ],
      const Color(0xff3b4039),
      basalt,
    );
    _deck(_shape(strait), mission.authoredTrack, basalt);
    _mast(2470, -88, basalt);
  }

  void _homeward() {
    const brass = Color(0xff927955);
    _yard(556, -390, 492, 171, brass);
    _yard(1435, 345, 486, 167, brass);
    _yard(2210, -462, 550, 199, brass);
    _sidings(685, 1010, -320, [-351, -286, -256]);
    _sidings(1515, 1890, 425, [389, 455, 488]);
    _sidings(2230, 2650, -389, [-425, -354, -315]);
    _mast(2528, -390, brass);
  }

  void _aster() {
    const civic = Color(0xff456160);
    _area(
      const [
        (-145, 110),
        (360, 103),
        (663, 323),
        (831, 452),
        (614, 472),
        (327, 218),
        (-145, 241),
      ],
      const Color(0xff112021),
      civic,
    );
    _line(const [(-110, 153), (330, 145), (648, 376)], civic, 3);
    _yard(158, -145, 182, 52, civic);
    _strata(const Offset(865, 604), 481, 196, civic, 7);
    _yard(816, 229, 373, 45, civic);
    _area(
      const [
        (2210, -266),
        (2670, -266),
        (3000, -204),
        (3150, -116),
        (3150, 143),
        (2990, 234),
        (2670, 276),
        (2210, 276),
        (2110, 172),
        (2110, -164),
      ],
      const Color(0xff0a1c1d),
      civic,
    );
    _yard(1120, 571, 346, 60, civic);
    _yard(1725, -542, 383, 51, civic);
    _sidings(2280, 3020, 0, const [-177, -117, -63, 66, 122, 179]);
    for (final y in [-150.0, -92.0, 89.0, 151.0]) {
      _box(2247, y, 548, 24, const Color(0xff162b2b), civic);
    }
    for (final radius in [67.0, 104.0, 175.0]) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(3000, 0), radius: radius),
        -math.pi / 2,
        math.pi,
        false,
        _stroke(civic, 3),
      );
    }
    _yard(2300, -358, 455, 54, civic);
    _yard(2300, 313, 471, 52, civic);
  }
}
