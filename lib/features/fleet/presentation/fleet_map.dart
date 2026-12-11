import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../domain/fleet.dart';
import 'strings.dart';

Color zoneColor(ColorScheme colors, int index) =>
    (colors.brightness == Brightness.light
            ? FleetPalette.light
            : FleetPalette.dark)
        .zone(index);

class FleetMap extends StatelessWidget {
  const FleetMap({
    required this.snapshot,
    required this.selectedVehicle,
    this.selectedZone,
    super.key,
  });
  final FleetSnapshot snapshot;
  final String? selectedVehicle;
  final String? selectedZone;

  @override
  Widget build(BuildContext context) {
    final l = labels(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Semantics(
      label: l.mapSemantics,
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: wide ? 400 : 312,
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                boundaryMargin: const EdgeInsets.all(80),
                child: CustomPaint(
                  painter: _MapPainter(
                    snapshot,
                    selectedVehicle,
                    selectedZone,
                    colors,
                    l.north,
                    theme.textTheme.bodyMedium?.fontFamily,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 14,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(l.schemaMap, style: theme.textTheme.labelMedium),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Projection {
  _Projection.from(List<GeoPoint> points, Size size) {
    var minX = points.first.longitude;
    var maxX = minX;
    var minY = points.first.latitude;
    var maxY = minY;
    for (final p in points.skip(1)) {
      minX = math.min(minX, p.longitude);
      maxX = math.max(maxX, p.longitude);
      minY = math.min(minY, p.latitude);
      maxY = math.max(maxY, p.latitude);
    }
    center = GeoPoint((minX + maxX) / 2, (minY + maxY) / 2);
    longitudeScale = math.max(.05, math.cos(center.latitude * math.pi / 180));
    final spanX = math.max(.002, (maxX - minX) * longitudeScale);
    final spanY = math.max(.002, maxY - minY);
    scale = math.max(
      1,
      math.min((size.width - 56) / spanX, (size.height - 76) / spanY),
    );
    origin = Offset(size.width / 2, size.height / 2);
  }
  late final GeoPoint center;
  late final double longitudeScale;
  late final double scale;
  late final Offset origin;

  Offset offset(GeoPoint point) =>
      origin +
      Offset(
        (point.longitude - center.longitude) * scale * longitudeScale,
        (center.latitude - point.latitude) * scale,
      );
}

class _MapPainter extends CustomPainter {
  const _MapPainter(
    this.snapshot,
    this.selectedVehicle,
    this.selectedZone,
    this.colors,
    this.north,
    this.fontFamily,
  );
  final FleetSnapshot snapshot;
  final String? selectedVehicle;
  final String? selectedZone;
  final ColorScheme colors;
  final String? fontFamily;
  final String north;

  void _text(
    Canvas canvas,
    String value,
    Offset at,
    Color color, {
    double size = 11,
    bool strong = false,
  }) {
    final wording = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 120);
    wording.paint(canvas, at);
    wording.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = colors.surfaceContainerLow;
    canvas.drawRect(Offset.zero & size, base);
    final grid = Paint()..color = colors.outlineVariant.withValues(alpha: .48);
    for (var x = 20.0; x < size.width; x += 27) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 20.0; y < size.height; y += 27) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final selected = snapshot.vehicles
        .where((item) => item.id == selectedVehicle)
        .firstOrNull;
    final points = [
      for (final zone in snapshot.zones) ...zone.rings.expand((ring) => ring),
      for (final vehicle in snapshot.vehicles)
        if (vehicle.fix case final fix?) fix.point,
      ...?selected?.trail,
    ];
    if (points.isEmpty) return;
    final projection = _Projection.from(points, size);
    for (final (index, zone) in snapshot.zones.indexed) {
      final accent = zoneColor(colors, index);
      final active = selectedZone == zone.id;
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in zone.rings) {
        final start = projection.offset(ring.first);
        path.moveTo(start.dx, start.dy);
        for (final point in ring.skip(1)) {
          final pixel = projection.offset(point);
          path.lineTo(pixel.dx, pixel.dy);
        }
        path.close();
      }
      canvas.drawPath(
        path,
        Paint()..color = accent.withValues(alpha: active ? .28 : .16),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 2.7 : 1.6,
      );
      final box = path.getBounds();
      if (box.width > 62 && box.height > 30) {
        _text(
          canvas,
          zone.label,
          Offset(box.left + 6, box.top + 6),
          colors.onSurface,
          strong: true,
        );
      }
    }
    if (selected != null && selected.trail.length > 1) {
      final way = Path();
      final start = projection.offset(selected.trail.first);
      way.moveTo(start.dx, start.dy);
      for (final point in selected.trail.skip(1)) {
        final pixel = projection.offset(point);
        way.lineTo(pixel.dx, pixel.dy);
      }
      canvas.drawPath(
        way,
        Paint()
          ..color = colors.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        way,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (final vehicle in snapshot.vehicles) {
      final fix = vehicle.fix;
      if (fix == null) continue;
      final marker = projection.offset(fix.point);
      final active = vehicle.id == selectedVehicle;
      canvas.drawCircle(
        marker,
        active ? 10 : 7,
        Paint()..color = colors.surface,
      );
      canvas.drawCircle(
        marker,
        active ? 7.4 : 5,
        Paint()..color = active ? colors.primary : colors.tertiary,
      );
      final anchor = Offset(
        marker.dx < 103 ? marker.dx + 12 : marker.dx - 59,
        marker.dy + 10,
      );
      _text(canvas, vehicle.label, anchor, colors.onSurface, strong: true);
    }
    final northAxis = Paint()
      ..color = colors.onSurface
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final northX = size.width - 22;
    canvas.drawLine(Offset(northX, 36), Offset(northX, 54), northAxis);
    final pointer = Path()
      ..moveTo(northX - 4, 40)
      ..lineTo(northX, 34)
      ..lineTo(northX + 4, 40);
    canvas.drawPath(pointer, northAxis..style = PaintingStyle.stroke);
    _text(
      canvas,
      north,
      Offset(northX - 3, 19),
      colors.onSurface,
      strong: true,
    );
    final meters = 68 * 111195 / projection.scale;
    final unit = math
        .pow(10, (math.log(meters) / math.ln10).floor())
        .toDouble();
    final value = meters / unit;
    final nice =
        (value >= 5
            ? 5
            : value >= 2
            ? 2
            : 1) *
        unit;
    final length = nice * projection.scale / 111195;
    final bottom = size.height - 18;
    final scalePaint = Paint()
      ..color = colors.onSurface
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(14, bottom),
      Offset(14 + length, bottom),
      scalePaint,
    );
    canvas.drawLine(Offset(14, bottom - 3), Offset(14, bottom + 3), scalePaint);
    canvas.drawLine(
      Offset(14 + length, bottom - 3),
      Offset(14 + length, bottom + 3),
      scalePaint,
    );
    final caption = nice >= 1000
        ? '${(nice / 1000).toStringAsFixed(0)} km'
        : '${nice.toStringAsFixed(0)} m';
    _text(canvas, caption, Offset(14, bottom - 16), colors.onSurface, size: 10);
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.snapshot != snapshot ||
      old.selectedVehicle != selectedVehicle ||
      old.selectedZone != selectedZone ||
      old.colors != colors ||
      old.north != north;
}
