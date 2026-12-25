import 'package:material_ui/material_ui.dart';

class MapPinData {
  final String city;
  final String country;
  final double mapX; // 0..100
  final double mapY; // 0..56
  final int count;

  const MapPinData({
    required this.city,
    required this.country,
    required this.mapX,
    required this.mapY,
    required this.count,
  });
}

class WorldMapCard extends StatelessWidget {
  final List<MapPinData> pins;
  final ValueChanged<String> onCityTap;

  const WorldMapCard({
    super.key,
    required this.pins,
    required this.onCityTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final countries = pins.map((p) => p.country).toSet().length;

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Global Photo Map', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    Text('Tap a pin to filter by city', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
                Text(
                  '$countries countries · ${pins.length} cities',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 100 / 56,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    return Container(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                      ),
                      child: Stack(
                        children: [
                          CustomPaint(
                            size: Size(w, h),
                            painter: _WorldMapPainter(
                              landColor: scheme.surfaceContainerHighest,
                              gridColor: scheme.outlineVariant.withValues(alpha: 0.35),
                              arcColor: scheme.primary.withValues(alpha: 0.45),
                            ),
                          ),
                          for (final pin in pins)
                            Positioned(
                              left: (pin.mapX / 100) * w - 26,
                              top: (pin.mapY / 56) * h - 22,
                              width: 52,
                              child: GestureDetector(
                                onTap: () => onCityTap(pin.city),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: scheme.surface.withValues(alpha: 0.88),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        pin.city,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Container(
                                      width: 11 + pin.count * 2.0,
                                      height: 11 + pin.count * 2.0,
                                      decoration: BoxDecoration(
                                        color: scheme.primary,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: scheme.surface, width: 1.5),
                                        boxShadow: [
                                          BoxShadow(
                                            color: scheme.primary.withValues(alpha: 0.35),
                                            blurRadius: 6,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorldMapPainter extends CustomPainter {
  final Color landColor;
  final Color gridColor;
  final Color arcColor;

  _WorldMapPainter({
    required this.landColor,
    required this.gridColor,
    required this.arcColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100;
    final sy = size.height / 56;
    Offset pt(double x, double y) => Offset(x * sx, y * sy);

    final gridPaint = Paint()..color = gridColor..strokeWidth = 0.7;
    for (final y in [14.0, 28.0, 42.0]) {
      canvas.drawLine(pt(0, y), pt(100, y), gridPaint);
    }
    for (final x in [20.0, 40.0, 60.0, 80.0]) {
      canvas.drawLine(pt(x, 0), pt(x, 56), gridPaint);
    }

    final landPaint = Paint()..color = landColor..style = PaintingStyle.fill;
    final continents = [
      [pt(6, 14), pt(24, 11), pt(31, 18), pt(27, 28), pt(22, 34), pt(25, 40), pt(18, 38), pt(14, 32), pt(10, 25)],
      [pt(23, 41), pt(32, 42), pt(34, 49), pt(27, 54), pt(23, 48)],
      [pt(40, 14), pt(46, 12), pt(56, 16), pt(58, 24), pt(54, 32), pt(46, 32), pt(44, 24), pt(39, 20)],
      [pt(44, 34), pt(56, 34), pt(60, 42), pt(56, 51), pt(48, 51), pt(44, 42)],
      [pt(56, 14), pt(86, 16), pt(90, 26), pt(84, 38), pt(74, 40), pt(69, 48), pt(63, 43), pt(59, 32)],
      [pt(78, 44), pt(89, 44), pt(91, 51), pt(80, 52)],
    ];
    for (final poly in continents) {
      final path = Path()..moveTo(poly.first.dx, poly.first.dy);
      for (final p in poly.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, landPaint);
    }

    final arcPaint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final arcs = [
      [pt(16, 34), pt(31, 20), pt(47, 27)],
      [pt(47, 27), pt(57, 26), pt(66, 47)],
      [pt(66, 47), pt(76, 40), pt(83, 36)],
      [pt(42, 16), pt(46, 20), pt(49, 28)],
      [pt(49, 28), pt(52, 32), pt(54, 35)],
    ];
    for (final a in arcs) {
      final p = Path()
        ..moveTo(a[0].dx, a[0].dy)
        ..quadraticBezierTo(a[1].dx, a[1].dy, a[2].dx, a[2].dy);
      canvas.drawPath(p, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WorldMapPainter oldDelegate) =>
      landColor != oldDelegate.landColor ||
      gridColor != oldDelegate.gridColor ||
      arcColor != oldDelegate.arcColor;
}
