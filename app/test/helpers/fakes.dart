import 'dart:async';

import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/clock.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/data/settings_store.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/domain/ports/notifier.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
import 'package:jhumka_gira_re/domain/ports/position_buffer.dart';
import 'package:jhumka_gira_re/domain/ports/settings_store.dart';
import 'package:jhumka_gira_re/domain/ports/social_service.dart';
import 'package:jhumka_gira_re/domain/ports/tagging_service.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:riverpod/riverpod.dart';

class FakeClock implements Clock {
  FakeClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;

  void advance(Duration by) => current = current.add(by);
}

String Function() sequentialIds([String prefix = 'id']) {
  var next = 0;
  return () => '$prefix-${++next}';
}

/// In-memory server for record sync; [offline] makes every call fail.
class FakeRemoteRecords implements RemoteRecords {
  final records = <(RecordType, String), Json>{};
  bool offline = false;
  int creates = 0;
  int updates = 0;

  @override
  Future<void> create(RecordType type, Json json) async {
    _guard();
    // Same contract as AmplifyRecords: a duplicate create acts as an update.
    records[(type, json.str('id'))] = json;
    creates++;
  }

  @override
  Future<void> update(RecordType type, Json json) async {
    _guard();
    final key = (type, json.str('id'));
    if (!records.containsKey(key)) {
      throw const AppError(ErrorCode.validationError, 'missing');
    }
    records[key] = json;
    updates++;
  }

  @override
  Future<void> delete(RecordType type, String id) async {
    _guard();
    records.remove((type, id));
  }

  @override
  Future<List<Json>> listAll(RecordType type) async {
    _guard();
    return [
      for (final MapEntry(:key, :value) in records.entries)
        if (key.$1 == type) value,
    ];
  }

  void _guard() {
    if (offline) throw const AppError(ErrorCode.networkOffline);
  }
}

/// Location source driven by the test: set [access], [emit] fixes.
class FakeLocationSource implements LocationSource {
  FakeLocationSource({
    this.access = LocationAccess.granted,
    this.afterRequest = LocationAccess.granted,
  });

  LocationAccess access;
  LocationAccess afterRequest;
  int requests = 0;
  bool settingsOpened = false;

  /// What [current] answers (null: no fix).
  GeoPoint? here = (lat: 28.6334, lng: 77.2166);
  int currentCalls = 0;
  final _controller = StreamController<PathPoint>.broadcast();

  bool get listening => _controller.hasListener;

  void emit(PathPoint fix) => _controller.add(fix);

  @override
  Future<LocationAccess> check() async => access;

  @override
  Future<LocationAccess> request() async {
    requests++;
    return access = afterRequest;
  }

  @override
  Stream<PathPoint> positions() => _controller.stream;

  @override
  Future<GeoPoint?> current() async {
    currentCalls++;
    return here;
  }

  @override
  Future<void> openSettings() async => settingsOpened = true;
}

class FakeNotifier implements DeviceNotifier {
  FakeNotifier({this.allowed = true});

  bool allowed;
  int permissionRequests = 0;
  final shown = <({String tripId, String checkId, String body})>[];
  final cancelled = <String>[];

  /// "All good" taps waiting to be applied (as the background isolate
  /// records them).
  final quickAnswers = <QuickAnswer>[];
  final _opened = StreamController<CheckRef>.broadcast();
  CheckRef? launch;
  var _nextQuickId = 0;

  void tapAllGood(String tripId, String checkId, DateTime at) => quickAnswers
      .add((id: ++_nextQuickId, tripId: tripId, checkId: checkId, at: at));

  void tapNotification(String tripId, String checkId) =>
      _opened.add((tripId: tripId, checkId: checkId));

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return allowed;
  }

  @override
  Future<void> showDepartureCheck({
    required String tripId,
    required String checkId,
    required String body,
  }) async => shown.add((tripId: tripId, checkId: checkId, body: body));

  @override
  Future<void> cancelDepartureCheck(String checkId) async =>
      cancelled.add(checkId);

  @override
  Future<List<QuickAnswer>> pendingQuickAnswers() async => [...quickAnswers];

  @override
  Future<void> removeQuickAnswers(List<int> ids) async =>
      quickAnswers.removeWhere((a) => ids.contains(a.id));

  @override
  Stream<CheckRef> get openedChecks => _opened.stream;

  @override
  Future<CheckRef?> takeLaunchCheck() async {
    final ref = launch;
    launch = null;
    return ref;
  }
}

/// Server path store with an [offline] switch; records every accepted point.
class FakePathStore implements PathStore {
  bool offline = false;
  int calls = 0;
  final received = <PathPoint>[];

  /// Makes the next push fail with this code (once).
  ErrorCode? failNext;
  List<RejectedPoint> rejectNext = const [];

  @override
  Future<Result<PushResult>> pushPositions(
    String tripId,
    List<PathPoint> points,
  ) async {
    calls++;
    if (offline) return Err.of(ErrorCode.networkOffline);
    if (failNext case final code?) {
      failNext = null;
      return Err.of(code);
    }
    received.addAll(points);
    final rejected = rejectNext;
    rejectNext = const [];
    return Ok((accepted: points.length - rejected.length, rejected: rejected));
  }

  @override
  Future<Result<List<PathPoint>>> tripPath(
    String tripId, {
    DateTime? from,
    DateTime? to,
  }) async => offline ? Err.of(ErrorCode.networkOffline) : Ok([...received]);

  final deletedTrips = <String>[];

  @override
  Future<Result<void>> deleteTripData(String tripId) async {
    if (offline) return Err.of(ErrorCode.networkOffline);
    deletedTrips.add(tripId);
    return const Ok(null);
  }
}

/// Records uploads; [failOn] makes the upload of that file name fail.
class FakePhotoStore implements PhotoStore {
  final uploads = <String>[];
  String? failOn;

  @override
  Future<Result<String>> upload({
    required String localPath,
    required String tripId,
    required String fileName,
  }) async {
    if (fileName == failOn) return Err.of(ErrorCode.uploadFailed);
    uploads.add(fileName);
    return Ok('fitchecks/me/$tripId/$fileName');
  }

  @override
  Future<Result<Uri>> viewUrl(String key) async =>
      Ok(Uri.parse('https://example.invalid/$key'));

  final deleted = <String>[];
  bool failDelete = false;

  @override
  Future<Result<void>> delete(String key) async {
    if (failDelete) return Err.of(ErrorCode.networkOffline);
    deleted.add(key);
    return const Ok(null);
  }
}

/// Returns [next] once per call (default: one item); records the calls.
class ScriptedTaggingService implements TaggingService {
  ScriptedTaggingService([Result<TaggingResult>? next])
    : next =
          next ??
          const Ok(
            TaggingResult(items: [], skipped: [], modelId: 'test'),
          );

  Result<TaggingResult> next;
  final calls = <({String fitcheck, List<String> items})>[];

  @override
  Future<Result<TaggingResult>> tagFitcheck({
    required String tripId,
    required String fitcheckPhotoKey,
    required List<String> itemPhotoKeys,
  }) async {
    calls.add((fitcheck: fitcheckPhotoKey, items: itemPhotoKeys));
    return next;
  }
}

/// The local demo friends service, recording the calls tests check and
/// failing the ones named in [failing] with that code.
class FakeSocialService extends LocalSocialService {
  FakeSocialService({super.clock});

  final failing = <String, ErrorCode>{};
  final calls = <String>[];
  final presence = <GeoPoint>[];
  final shared = <ShareSnapshot>[];

  Future<Result<T>> _call<T>(String name, Future<Result<T>> Function() run) {
    calls.add(name);
    if (failing[name] case final code?) return Future.value(Err.of(code));
    return run();
  }

  @override
  Future<Result<SocialOverview>> overview() =>
      _call('overview', super.overview);

  @override
  Future<Result<SocialProfile>> setProfile({String? name, bool? sharing}) =>
      _call('setProfile', () => super.setProfile(name: name, sharing: sharing));

  @override
  Future<Result<Friend>> addFriend(String code) =>
      _call('addFriend', () => super.addFriend(code));

  @override
  Future<Result<void>> setPresence(GeoPoint position) {
    presence.add(position);
    return _call('setPresence', () => super.setPresence(position));
  }

  @override
  Future<Result<String>> shareLost({
    required String friendId,
    required String tripId,
    required ShareSnapshot snapshot,
  }) {
    shared.add(snapshot);
    return _call(
      'shareLost',
      () => super.shareLost(
        friendId: friendId,
        tripId: tripId,
        snapshot: snapshot,
      ),
    );
  }

  @override
  Future<Result<LostShare>> share(String shareId) =>
      _call('share', () => super.share(shareId));

  @override
  Future<Result<ChatMessage>> sendMessage(String shareId, String text) =>
      _call('sendMessage', () => super.sendMessage(shareId, text));

  @override
  Future<Result<void>> endShare(String shareId) =>
      _call('endShare', () => super.endShare(shareId));

  @override
  Future<Result<void>> deleteTripShares(String tripId) =>
      _call('deleteTripShares', () => super.deleteTripShares(tripId));
}

/// Overrides wiring the app in fake mode, with deterministic time and ids.
List<Override> fakeAppOverrides({
  required FakeClock clock,
  RecordTripRepository? repository,
  LocationSource? location,
  PositionBuffer? buffer,
  PathStore? pathStore,
  DeviceNotifier? notifier,
  TaggingService? tagging,
  PhotoStore? photos,
  PlaceSearch? places,
  SettingsStore? settings,
  SocialService? social,
  String idPrefix = 'trip',
}) => [
  clockProvider.overrideWithValue(clock),
  idGeneratorProvider.overrideWithValue(sequentialIds(idPrefix)),
  tripRepositoryProvider.overrideWithValue(
    repository ?? RecordTripRepository(MemoryLocalStore()),
  ),
  authGatewayProvider.overrideWithValue(const LocalOnlyAuthGateway()),
  locationSourceProvider.overrideWithValue(location ?? FakeLocationSource()),
  positionBufferProvider.overrideWithValue(buffer ?? MemoryPositionBuffer()),
  pathStoreProvider.overrideWithValue(pathStore ?? FakePathStore()),
  notifierProvider.overrideWithValue(notifier ?? FakeNotifier()),
  taggingServiceProvider.overrideWithValue(tagging ?? ScriptedTaggingService()),
  photoStoreProvider.overrideWithValue(photos ?? FakePhotoStore()),
  placeSearchProvider.overrideWithValue(places ?? const FakePlaceSearch()),
  settingsStoreProvider.overrideWithValue(
    settings ?? MemorySettingsStore(const DepartureSettings()),
  ),
  socialServiceProvider.overrideWithValue(
    social ?? LocalSocialService(clock: clock),
  ),
];

/// A container wired like the app in fake mode, with deterministic time/ids.
ProviderContainer testContainer({
  required FakeClock clock,
  RecordTripRepository? repository,
  LocationSource? location,
  PositionBuffer? buffer,
  PathStore? pathStore,
  DeviceNotifier? notifier,
  TaggingService? tagging,
  PhotoStore? photos,
  PlaceSearch? places,
  SettingsStore? settings,
  SocialService? social,
  List<Override> extra = const [],
}) => ProviderContainer.test(
  retry: (_, _) => null,
  overrides: [
    ...fakeAppOverrides(
      clock: clock,
      repository: repository,
      location: location,
      buffer: buffer,
      pathStore: pathStore,
      notifier: notifier,
      tagging: tagging,
      photos: photos,
      places: places,
      settings: settings,
      social: social,
    ),
    ...extra,
  ],
);

/// A fix [i] steps of ~11 m north of Connaught Place, [i] * 8 s after [t0].
PathPoint walkFix(DateTime t0, int i, {double accuracy = 8}) => PathPoint(
  lat: 28.6315 + i * 0.0001,
  lng: 77.2167,
  t: t0.add(Duration(seconds: i * 8)),
  accuracy: accuracy,
);
