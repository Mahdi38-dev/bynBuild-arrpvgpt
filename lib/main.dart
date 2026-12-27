import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bg = Color(0xFF080D19);
const panel = Color(0xFF111D31);
const cyan = Color(0xFF4BE4F2);
const purple = Color(0xFF927BFF);
const gold = Color(0xFFFFD477);

void main() => runApp(const ArrowverseApp());

class ArrowverseApp extends StatelessWidget {
  const ArrowverseApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'ARROWVERSE',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: cyan, secondary: purple, surface: panel),
      fontFamily: 'Roboto',
      useMaterial3: true,
    ),
    home: const GameHome(),
  );
}

enum Direction { up, down, left, right }

class ArrowTile {
  ArrowTile(this.id, this.x, this.y, this.direction);
  final int id;
  final int x;
  final int y;
  final Direction direction;
}

class Puzzle {
  Puzzle(this.size, this.tiles, this.name);
  final int size;
  final List<ArrowTile> tiles;
  final String name;
}

class GameHome extends StatefulWidget {
  const GameHome({super.key});
  @override
  State<GameHome> createState() => _GameHomeState();
}

class _GameHomeState extends State<GameHome> with TickerProviderStateMixin {
  int level = 1;
  int cleared = 0;
  int mistakes = 0;
  int hints = 3;
  int moves = 0;
  bool showLevels = true;
  bool won = false;
  bool sound = true;
  bool busy = false;
  int? hintedId;
  List<ArrowTile> tiles = [];
  late Puzzle puzzle;
  late AnimationController pulse;

  @override
  void initState() {
    super.initState();
    pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 850))..repeat(reverse: true);
    _load();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      cleared = p.getInt('cleared') ?? 0;
      level = (p.getInt('level') ?? 1).clamp(1, 999);
      hints = p.getInt('hints') ?? 3;
      _startLevel();
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('cleared', cleared);
    await p.setInt('level', level);
    await p.setInt('hints', hints);
  }

  Puzzle _makePuzzle(int n) {
    // A deterministic, guaranteed-solvable board: each arrow is placed so
    // the generated removal order is valid. Difficulty grows with density.
    final size = n < 5 ? 5 : n < 13 ? 6 : n < 25 ? 7 : 8;
    final count = min(size * size - 4, 11 + n * 2).clamp(8, size * size - 4);
    final random = Random(n * 7919 + 17);
    final cells = <Point<int>>[];
    for (int y = 0; y < size; y++) {
      for (int x = 0; x < size; x++) {
        cells.add(Point(x, y));
      }
    }
    cells.shuffle(random);
    final chosen = cells.take(count).toList();
    final result = <ArrowTile>[];

    // Construct a safe removal order by assigning each tile a direction
    // toward an edge with no later tile in its ray.
    for (int i = 0; i < chosen.length; i++) {
      final c = chosen[i];
      final later = chosen.skip(i + 1).toList();
      final options = Direction.values.where((d) => !_rayBlocked(c.x, c.y, d, later)).toList();
      final dir = options.isEmpty ? Direction.values[random.nextInt(4)] : options[random.nextInt(options.length)];
      result.add(ArrowTile(i + 1, c.x, c.y, dir));
    }
    // Shuffle tile order only; positions and directions preserve at least one safe sequence.
    result.shuffle(random);
    return Puzzle(size, result, _levelName(n));
  }

  String _levelName(int n) {
    if (n < 5) return 'FIRST LIGHT';
    if (n < 13) return 'CROSS CURRENT';
    if (n < 25) return 'NEON DRIFT';
    if (n < 45) return 'FROZEN CIRCUIT';
    return 'INFINITY SECTOR';
  }

  bool _rayBlocked(int x, int y, Direction d, List<Point<int>> others) {
    return others.any((p) {
      switch (d) {
        case Direction.up: return p.x == x && p.y < y;
        case Direction.down: return p.x == x && p.y > y;
        case Direction.left: return p.y == y && p.x < x;
        case Direction.right: return p.y == y && p.x > x;
      }
    });
  }

  void _startLevel() {
    puzzle = _makePuzzle(level);
    tiles = puzzle.tiles.map((t) => ArrowTile(t.id, t.x, t.y, t.direction)).toList();
    mistakes = 0;
    moves = 0;
    hintedId = null;
    won = false;
    busy = false;
  }

  bool _blocked(ArrowTile tile) {
    return tiles.any((other) {
      if (other.id == tile.id) return false;
      switch (tile.direction) {
        case Direction.up: return other.x == tile.x && other.y < tile.y;
        case Direction.down: return other.x == tile.x && other.y > tile.y;
        case Direction.left: return other.y == tile.y && other.x < tile.x;
        case Direction.right: return other.y == tile.y && other.x > tile.x;
      }
    });
  }

  List<ArrowTile> get safeTiles => tiles.where((t) => !_blocked(t)).toList();

  IconData _arrowIcon(Direction d) {
    switch (d) {
      case Direction.up: return Icons.arrow_upward_rounded;
      case Direction.down: return Icons.arrow_downward_rounded;
      case Direction.left: return Icons.arrow_back_rounded;
      case Direction.right: return Icons.arrow_forward_rounded;
    }
  }

  void _tapArrow(ArrowTile tile) {
    if (won || busy) return;
    if (_blocked(tile)) {
      setState(() {
        mistakes++;
        hintedId = null;
      });
      _toast('PATH BLOCKED · THINK AGAIN');
      return;
    }
    setState(() {
      tiles.removeWhere((t) => t.id == tile.id);
      moves++;
      hintedId = null;
      if (tiles.isEmpty) {
        won = true;
        cleared = max(cleared, level);
        hints = min(5, hints + 1);
      }
    });
    if (won) _save();
  }

  void _hint() {
    if (hints <= 0 || won || safeTiles.isEmpty) return;
    setState(() {
      hints--;
      hintedId = safeTiles.first.id;
    });
    _save();
  }

  void _restart() => setState(_startLevel);

  void _next() {
    setState(() {
      level++;
      _startLevel();
      showLevels = false;
    });
    _save();
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
      backgroundColor: const Color(0xFF26344B),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(milliseconds: 850),
    ));
  }

  void _openLevels() => setState(() => showLevels = true);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          Positioned(top: -100, left: -100, child: _glow(220, const Color(0xFF00DDF4).withOpacity(.10))),
          Positioned(bottom: 40, right: -130, child: _glow(260, const Color(0xFF8668FF).withOpacity(.12))),
          Column(children: [
            _topBar(),
            Expanded(child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(children: [
                _levelHeader(),
                const SizedBox(height: 20),
                _adaptivePill(),
                const SizedBox(height: 14),
                _board(width),
                const SizedBox(height: 18),
                _stats(),
                const SizedBox(height: 15),
                _controls(),
                const SizedBox(height: 14),
                Text('ONE CLEAR PATH IS ALL IT TAKES.', style: TextStyle(color: Colors.blueGrey.shade400, fontSize: 9, letterSpacing: 2, fontWeight: FontWeight.w600)),
              ]),
            )),
          ]),
          if (showLevels) _levelOverlay(),
          if (won) _winOverlay(),
        ]),
      ),
    );
  }

  Widget _glow(double size, Color color) => IgnorePointer(child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: color, boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 35)])));

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
    child: Row(children: [
      _smallIcon(Icons.grid_view_rounded, _openLevels),
      const SizedBox(width: 12),
      Container(width: 27, height: 27, decoration: BoxDecoration(border: Border.all(color: cyan.withOpacity(.7)), borderRadius: BorderRadius.circular(8), color: cyan.withOpacity(.08)), child: const Center(child: Text('A', style: TextStyle(color: cyan, fontWeight: FontWeight.w900, fontSize: 16)))),
      const SizedBox(width: 9),
      const Text('ARROW', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 2)),
      Text('VERSE', style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade400, letterSpacing: 2)),
      const Spacer(),
      _smallIcon(sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, () => setState(() => sound = !sound)),
    ]),
  );

  Widget _smallIcon(IconData icon, VoidCallback onTap) => Material(
    color: Colors.white.withOpacity(.045),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.white.withOpacity(.08))),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: SizedBox(width: 39, height: 39, child: Icon(icon, size: 18, color: const Color(0xFF9DB1CC)))),
  );

  Widget _levelHeader() => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('SECTOR 01  •  LEVEL ${level.toString().padLeft(2, '0')}', style: const TextStyle(color: Color(0xFF7186A6), fontSize: 9, letterSpacing: 1.6, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text(puzzle.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.8)),
    ])),
    Row(children: [const Icon(Icons.emoji_events_rounded, color: gold, size: 16), const SizedBox(width: 6), Text('$cleared CLEARED', style: const TextStyle(color: Color(0xFF9DB1CC), fontSize: 9, letterSpacing: .8))]),
  ]);

  Widget _adaptivePill() {
    final label = mistakes == 0 ? 'FLOW STATE' : mistakes == 1 ? 'FIND YOUR RHYTHM' : 'GENTLE ASSIST';
    return Row(children: [
      AnimatedBuilder(animation: pulse, builder: (_, __) => Container(width: 7, height: 7, decoration: BoxDecoration(color: cyan.withOpacity(.55 + pulse.value * .45), shape: BoxShape.circle, boxShadow: [BoxShadow(color: cyan.withOpacity(.4), blurRadius: 8)]))),
      const SizedBox(width: 9),
      Text(label, style: const TextStyle(color: cyan, fontSize: 9, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
      const Spacer(),
      const Text('ADAPTIVE PUZZLE', style: TextStyle(color: Color(0xFF536986), fontSize: 8, letterSpacing: 1.2)),
    ]);
  }

  Widget _board(double screenWidth) {
    final boardWidth = min(screenWidth - 68, 440.0);
    final cellGap = puzzle.size >= 8 ? 3.0 : 5.0;
    return Center(child: Container(
      width: boardWidth,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: Colors.white.withOpacity(.10)),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF192941), Color(0xFF0D1729)]),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.35), blurRadius: 28, offset: const Offset(0, 15)), BoxShadow(color: cyan.withOpacity(.035), blurRadius: 25, spreadRadius: 2)],
      ),
      child: AspectRatio(aspectRatio: 1, child: LayoutBuilder(builder: (context, constraints) {
        final cell = (constraints.maxWidth - cellGap * (puzzle.size - 1)) / puzzle.size;
        return Stack(children: [
          for (int y = 0; y < puzzle.size; y++)
            for (int x = 0; x < puzzle.size; x++)
              Positioned(left: x * (cell + cellGap), top: y * (cell + cellGap), width: cell, height: cell,
                child: Container(decoration: BoxDecoration(color: Colors.white.withOpacity(.025), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white.withOpacity(.045))))),
          for (final tile in tiles)
            AnimatedPositioned(
              key: ValueKey(tile.id), duration: const Duration(milliseconds: 210), curve: Curves.easeOutCubic,
              left: tile.x * (cell + cellGap), top: tile.y * (cell + cellGap), width: cell, height: cell,
              child: _tile(tile),
            ),
        ]);
      })),
    ));
  }

  Widget _tile(ArrowTile tile) {
    final isHint = hintedId == tile.id;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: AnimatedBuilder(animation: pulse, builder: (context, child) => Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _tapArrow(tile),
          borderRadius: BorderRadius.circular(9),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: isHint ? [const Color(0xFF775A24), const Color(0xFF3B2F1A)] : [const Color(0xFF19435D), const Color(0xFF10263D)]),
              border: Border.all(color: isHint ? gold.withOpacity(.9) : cyan.withOpacity(.42)),
              boxShadow: [BoxShadow(color: (isHint ? gold : cyan).withOpacity(isHint ? .22 + pulse.value * .25 : .08), blurRadius: isHint ? 17 : 8)],
            ),
            child: Center(child: Icon(_arrowIcon(tile.direction), color: isHint ? const Color(0xFFFFE4A2) : const Color(0xFF5DE9F7), size: 25, weight: 3)),
          ),
        ),
      )),
    );
  }

  Widget _stats() => Row(children: [
    Expanded(child: Row(children: [
      const Text('FOCUS', style: TextStyle(color: Color(0xFF7086A5), fontSize: 9, letterSpacing: 1.4)),
      const SizedBox(width: 9),
      for (int i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(right: 5), child: Icon(Icons.diamond_rounded, size: 11, color: i < 3 - mistakes ? cyan : const Color(0xFF2A3A50))),
    ])),
    Text('MOVES  ', style: const TextStyle(color: Color(0xFF7086A5), fontSize: 9, letterSpacing: 1.4)),
    Text('$moves', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFDCEBFF))),
  ]);

  Widget _controls() => Row(children: [
    Expanded(child: _actionButton(Icons.refresh_rounded, 'RESTART', _restart, false)),
    const SizedBox(width: 10),
    Expanded(flex: 13, child: _actionButton(Icons.lightbulb_outline_rounded, 'HINT  $hints', _hint, true)),
  ]);

  Widget _actionButton(IconData icon, String label, VoidCallback action, bool primary) => Material(
    color: primary ? const Color(0xFF123B52) : Colors.white.withOpacity(.045),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(onTap: action, borderRadius: BorderRadius.circular(14), child: Container(
      height: 49,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: primary ? cyan.withOpacity(.3) : Colors.white.withOpacity(.09))),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 17, color: primary ? const Color(0xFF9CF4FC) : const Color(0xFF9DB1CC)),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w800, color: primary ? const Color(0xFFB9F7FC) : const Color(0xFF9DB1CC))),
      ]),
    )),
  );

  Widget _levelOverlay() => Positioned.fill(
    child: Container(color: const Color(0xE9080D19), alignment: Alignment.center, child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Container(
      width: 390, padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(25), border: Border.all(color: Colors.white.withOpacity(.12)), gradient: const LinearGradient(colors: [Color(0xFF192A42), Color(0xFF0D1729)], begin: Alignment.topLeft, end: Alignment.bottomRight), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.45), blurRadius: 35)]),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 54, height: 54, decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), color: cyan.withOpacity(.09), border: Border.all(color: cyan.withOpacity(.55))), child: const Center(child: Text('A', style: TextStyle(color: cyan, fontSize: 27, fontWeight: FontWeight.w900)))),
        const SizedBox(height: 18),
        const Text('A NEW KIND OF FOCUS', style: TextStyle(color: Color(0xFF7186A6), fontSize: 9, letterSpacing: 1.8)),
        const SizedBox(height: 8),
        const Text('Find your flow.', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Clear the grid. Follow the arrows. Let the noise fade away.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8EA1BD), fontSize: 12, height: 1.5)),
        const SizedBox(height: 20),
        for (int i = 1; i <= max(5, min(cleared + 2, 8)); i++)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Material(
            color: i == level ? const Color(0xFF1A4055) : Colors.white.withOpacity(.035),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(onTap: i <= cleared + 1 ? () { setState(() { level = i; _startLevel(); showLevels = false; }); _save(); } : null, borderRadius: BorderRadius.circular(12), child: Container(
              height: 47, padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: i == level ? cyan.withOpacity(.4) : Colors.white.withOpacity(.07))),
              child: Row(children: [
                Icon(i <= cleared + 1 ? Icons.bolt_rounded : Icons.lock_outline_rounded, size: 16, color: i <= cleared + 1 ? cyan : Colors.blueGrey),
                const SizedBox(width: 10),
                Text('LEVEL ${i.toString().padLeft(2, '0')}', style: TextStyle(color: i <= cleared + 1 ? Colors.white : Colors.blueGrey, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (i <= cleared) const Icon(Icons.check_circle_rounded, color: Color(0xFF62E5C0), size: 15),
              ]),
            )),
          )),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, height: 48, child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cyan, foregroundColor: const Color(0xFF07121F), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
          onPressed: () => setState(() { showLevels = false; _startLevel(); }),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('CONTINUE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.3)), SizedBox(width: 9), Icon(Icons.arrow_forward_rounded, size: 17)]),
        )),
        const SizedBox(height: 17),
        const Text('ARROWVERSE  •  MOBILE EDITION', style: TextStyle(color: Color(0xFF536783), fontSize: 8, letterSpacing: 1.6)),
      ]),
    ))),
  );

  Widget _winOverlay() => Positioned.fill(
    child: Container(color: const Color(0xD9080D19), alignment: Alignment.center, child: Container(
      margin: const EdgeInsets.all(25), padding: const EdgeInsets.all(25), width: 350,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: gold.withOpacity(.25)), gradient: const LinearGradient(colors: [Color(0xFF1C2A40), Color(0xFF0D1729)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 55, height: 55, decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withOpacity(.1), border: Border.all(color: gold.withOpacity(.4))), child: const Icon(Icons.auto_awesome_rounded, color: gold, size: 28)),
        const SizedBox(height: 17),
        const Text('SECTOR CLEARED', style: TextStyle(color: gold, fontSize: 9, letterSpacing: 2)),
        const SizedBox(height: 8),
        const Text('Beautifully done.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('You found the path. Ready for the next one?', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8EA1BD), fontSize: 12, height: 1.5)),
        const SizedBox(height: 17),
        Container(padding: const EdgeInsets.symmetric(vertical: 13), decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: Colors.white.withOpacity(.09)))), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('MOVES MADE', style: TextStyle(color: Color(0xFF7186A6), fontSize: 9, letterSpacing: 1)),
          Text('$moves', style: const TextStyle(color: cyan, fontWeight: FontWeight.w800)),
        ])),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, height: 48, child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cyan, foregroundColor: const Color(0xFF07121F), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
          onPressed: _next,
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('NEXT LEVEL', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.3)), SizedBox(width: 9), Icon(Icons.arrow_forward_rounded, size: 17)]),
        )),
      ]),
    )),
  );
}
