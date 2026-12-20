import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// What a map pin stands for (FR-5.7): the trip start, a stay's check, a
/// stop inside a lost window (A3), a friend (FR-9.4) or a place on a shared
/// search (FR-9.5).
enum PinKind { start, pending, allGood, missing, stop, friend, place }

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

typedef LostMapBuilder =
    Widget Function(
      List<PathPoint> path,
      List<PathPoint> segment,
      List<MapPin> pins,
    );

/// Builds a map fitted to `segment`, or to the pins when there is no path:
/// Lost Mode (FR-6.2), the friends map (FR-9.4) and a shared search
/// (FR-9.5). Overridden in widget tests.
final lostMapBuilderProvider = Provider<LostMapBuilder>(
  (ref) =>
      (path, segment, pins) => TripMap(
        path: path,
        pins: pins,
        highlight: segment,
        onPinTap: (_) {},
      ),
);

/// MapLibre map with the live path (FR-3.3), the live position as the round
/// logo, and stay pins (FR-5.7). New fixes extend the newest line; every 50
/// points a new line starts, so an update never redraws the whole path. Pins
/// are added, recoloured or removed one by one. The camera follows the latest
/// fix, except in Lost Mode.
class TripMap extends StatefulWidget {
  const TripMap({
    required this.path,
    required this.pins,
    required this.onPinTap,
    this.highlight,
    super.key,
  });

  final List<PathPoint> path;
  final List<MapPin> pins;
  final void Function(String pinId) onPinTap;

  /// Lost Mode (FR-6.2): this part of [path] is drawn in red over the greyed
  /// path, and the camera fits it instead of following the latest fix.
  final List<PathPoint>? highlight;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  static const chunk = 50;
  static const _connaughtPlace = LatLng(28.6315, 77.2167);
  static const Map<PinKind, String> _colors = {
    PinKind.start: '#C43B70',
    PinKind.pending: '#E88D5E',
    PinKind.allGood: '#15803D',
    PinKind.missing: '#B41340',
    PinKind.stop: '#9B4D8C',
    PinKind.friend: '#735F68',
    PinKind.place: '#C66939',
  };

  MapLibreMapController? _controller;
  var _styleReady = false;
  Line? _openLine;
  var _lineStart = 0;
  final _circles = <String, ({Circle circle, PinKind kind})>{};
  var _syncing = false;
  var _again = false;
  Line? _highlightLine;
  List<PathPoint>? _drawnHighlight;
  Symbol? _here;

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
        await _syncHighlight();
        await _syncPins();
      } while (_again && mounted);
    } on PlatformException {
      // A call in flight when the screen closed fails on the destroyed map.
      if (mounted) rethrow;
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
      final lost = widget.highlight != null;
      final options = LineOptions(
        geometry: geometry,
        lineColor: lost ? '#E5CFD9' : '#C43B70',
        lineWidth: lost ? 4 : 5,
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
    if (widget.highlight != null) return;
    await _syncHere(c, path.last);
    await c.animateCamera(
      CameraUpdate.newLatLng(LatLng(path.last.lat, path.last.lng)),
    );
  }

  /// The live position (newest fix) is drawn as the app's round portrait logo.
  Future<void> _syncHere(MapLibreMapController c, PathPoint last) async {
    final options = SymbolOptions(
      geometry: LatLng(last.lat, last.lng),
      iconImage: 'here',
      iconSize: 0.35, // the 384 px round logo at about 44 dp
    );
    final here = _here;
    if (here == null) {
      final logo = await rootBundle.load('assets/images/logo.png');
      await c.addImage('here', logo.buffer.asUint8List());
      await c.setSymbolIconAllowOverlap(true);
      _here = await c.addSymbol(options);
    } else {
      await c.updateSymbol(here, options);
    }
  }

  /// Draws the lost window's segment once per new segment and fits the
  /// camera to it (to the whole path when the window has no points, to the
  /// pins when there is no path either).
  Future<void> _syncHighlight() async {
    final c = _controller;
    final segment = widget.highlight;
    if (!_styleReady || c == null || segment == null) return;
    if (identical(segment, _drawnHighlight)) return;
    _drawnHighlight = segment;
    if (_highlightLine case final line?) {
      _highlightLine = null;
      await c.removeLine(line);
    }
    if (segment.length >= 2) {
      _highlightLine = await c.addLine(
        LineOptions(
          geometry: [for (final p in segment) LatLng(p.lat, p.lng)],
          lineColor: '#B41340',
          lineWidth: 7,
        ),
      );
    }
    final focus = <({double lat, double lng})>[
      for (final p in segment.isEmpty ? widget.path : segment)
        (lat: p.lat, lng: p.lng),
    ];
    if (focus.isEmpty) {
      focus.addAll([for (final p in widget.pins) (lat: p.lat, lng: p.lng)]);
    }
    if (focus.isEmpty) return;
    // ~50 m margin, so a one-point focus still gives a sane zoom.
    const pad = 0.0005;
    var south = focus.first.lat;
    var north = south;
    var west = focus.first.lng;
    var east = west;
    for (final p in focus) {
      south = math.min(south, p.lat);
      north = math.max(north, p.lat);
      west = math.min(west, p.lng);
      east = math.max(east, p.lng);
    }
    await c.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south - pad, west - pad),
          northeast: LatLng(north + pad, east + pad),
        ),
        left: 32,
        top: 32,
        right: 32,
        bottom: 32,
      ),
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
    _styleReady = false; // a sync in flight stops at its next step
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
