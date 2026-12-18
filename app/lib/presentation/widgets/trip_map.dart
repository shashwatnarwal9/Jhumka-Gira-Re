import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// What a map pin stands for (FR-5.7): the trip start, or a stay's check.
enum PinKind { start, pending, allGood, missing }

typedef MapPin = ({String id, double lat, double lng, PinKind kind});

typedef TripMapBuilder =
    Widget Function(
      List<PathPoint> path,
      List<MapPin> pins,
      void Function(String pinId) onPinTap,
    );

/// Builds the trip map. Overridden in widget tests (platform views do not
/// render on the test host).
final tripMapBuilderProvider = Provider<TripMapBuilder>(
  (ref) =>
      (path, pins, onPinTap) =>
          TripMap(path: path, pins: pins, onPinTap: onPinTap),
);

/// MapLibre map with the live path (FR-3.3) and stay pins (FR-5.7). New fixes
/// extend the newest line; every 50 points a new line starts, so an update
/// never redraws the whole path. Pins are added, recoloured or removed one by
/// one. The camera follows the latest fix.
class TripMap extends StatefulWidget {
  const TripMap({
    required this.path,
    required this.pins,
    required this.onPinTap,
    super.key,
  });

  final List<PathPoint> path;
  final List<MapPin> pins;
  final void Function(String pinId) onPinTap;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  static const chunk = 50;
  static const _connaughtPlace = LatLng(28.6315, 77.2167);
  static const Map<PinKind, String> _colors = {
    PinKind.start: '#2E7D32',
    PinKind.pending: '#F9A825',
    PinKind.allGood: '#1565C0',
    PinKind.missing: '#C62828',
  };

  MapLibreMapController? _controller;
  var _styleReady = false;
  Line? _openLine;
  var _lineStart = 0;
  final _circles = <String, ({Circle circle, PinKind kind})>{};
  var _syncing = false;
  var _again = false;

  @override
  void didUpdateWidget(TripMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_sync());
  }

  /// One sync at a time; a change during a sync triggers one more pass.
  Future<void> _sync() async {
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _syncPath();
        await _syncPins();
      } while (_again && mounted);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncPath() async {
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

  Future<void> _syncPins() async {
    final c = _controller;
    if (!_styleReady || c == null) return;
    final wanted = {for (final p in widget.pins) p.id: p};
    for (final id in [..._circles.keys]) {
      final current = _circles[id]!;
      if (wanted[id]?.kind != current.kind) {
        await c.removeCircle(current.circle);
        _circles.remove(id);
      }
    }
    for (final pin in wanted.values) {
      if (_circles.containsKey(pin.id)) continue;
      final circle = await c.addCircle(
        CircleOptions(
          geometry: LatLng(pin.lat, pin.lng),
          circleRadius: pin.kind == PinKind.start ? 7 : 9,
          circleColor: _colors[pin.kind],
          circleStrokeWidth: 2,
          circleStrokeColor: '#FFFFFF',
        ),
        {'pinId': pin.id},
      );
      _circles[pin.id] = (circle: circle, kind: pin.kind);
    }
  }

  void _onCircleTapped(Circle circle) {
    final id = circle.data?['pinId'];
    if (id is String) widget.onPinTap(id);
  }

  @override
  void dispose() {
    _controller?.onCircleTapped.remove(_onCircleTapped);
    super.dispose();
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
      onMapCreated: (c) {
        _controller = c;
        c.onCircleTapped.add(_onCircleTapped);
      },
      onStyleLoadedCallback: () {
        _styleReady = true;
        unawaited(_sync());
      },
    );
  }
}
