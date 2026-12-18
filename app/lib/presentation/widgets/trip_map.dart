import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// Builds the trip map. Overridden in widget tests (platform views do not
/// render on the test host).
final tripMapBuilderProvider = Provider<Widget Function(List<PathPoint>)>(
  (ref) =>
      (path) => TripMap(path: path),
);

/// MapLibre map with the live path (FR-3.3). New fixes extend the newest
/// line; every 50 points a new line starts, so an update never redraws
/// the whole path. The camera follows the latest fix.
class TripMap extends StatefulWidget {
  const TripMap({required this.path, super.key});

  final List<PathPoint> path;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  static const chunk = 50;
  static const _connaughtPlace = LatLng(28.6315, 77.2167);

  MapLibreMapController? _controller;
  var _styleReady = false;
  Line? _openLine;
  var _lineStart = 0;

  @override
  void didUpdateWidget(TripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  Future<void> _sync() async {
    final c = _controller;
    final path = widget.path;
    if (!_styleReady || c == null || path.isEmpty) return;
    if (path.length < _lineStart) {
      _lineStart = 0;
      _openLine = null;
    }
    final geometry = [
      for (final p in path.sublist(_lineStart)) LatLng(p.lat, p.lng),
    ];
    if (geometry.length >= 2) {
      final options = LineOptions(
        geometry: geometry,
        lineColor: '#D84315',
        lineWidth: 5,
        lineOpacity: 0.9,
      );
      final line = _openLine;
      if (line == null) {
        _openLine = await c.addLine(options);
      } else {
        await c.updateLine(line, options);
      }
      if (geometry.length >= chunk) {
        _lineStart = path.length - 1;
        _openLine = null;
      }
    }
    await c.animateCamera(
      CameraUpdate.newLatLng(LatLng(path.last.lat, path.last.lng)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.path.isEmpty ? null : widget.path.first;
    return MapLibreMap(
      styleString: AppConfig.mapStyleUrl,
      initialCameraPosition: CameraPosition(
        target: first == null ? _connaughtPlace : LatLng(first.lat, first.lng),
        zoom: 16,
      ),
      onMapCreated: (c) => _controller = c,
      onStyleLoadedCallback: () {
        _styleReady = true;
        _sync();
      },
    );
  }
}
