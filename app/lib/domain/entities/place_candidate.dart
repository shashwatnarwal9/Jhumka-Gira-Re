import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:meta/meta.dart';

/// A place returned by `findPlacesAlong` (Amazon Location Places).
@immutable
class Place with ValueEquality {
  const Place({
    required this.placeId,
    required this.title,
    required this.lat,
    required this.lng,
    this.address = '',
    this.phone,
    this.categories = const [],
  });

  factory Place.fromJson(Json json) => Place(
    placeId: json.str('placeId'),
    title: json.str('title'),
    address: json.strOrNull('address') ?? '',
    lat: json.number('lat'),
    lng: json.number('lng'),
    phone: json.strOrNull('phone'),
    categories: json.strList('categories'),
  );

  final String placeId;
  final String title;
  final String address;
  final double lat;
  final double lng;
  final String? phone;
  final List<String> categories;

  GeoPoint get geo => (lat: lat, lng: lng);

  /// A4: a stop on the path with no listed place near it (no phone).
  bool get isUnlistedStop => placeId.startsWith('stop:');

  /// FR-7.2: a `tel:` link, or null without a usable number.
  Uri? get telUri {
    final digits = _digits;
    if (digits == null) return null;
    return Uri(
      scheme: 'tel',
      path: phone!.trim().startsWith('+') ? '+$digits' : digits,
    );
  }

  /// FR-7.3: `https://wa.me/<digits>?text=<message>`, or null without a
  /// number. wa.me takes text only (no photos).
  // ponytail: assumes the number has its country code (Places returns
  // international numbers); add a default country code if local ones appear.
  Uri? whatsAppUri(String message) {
    final digits = _digits;
    if (digits == null) return null;
    return Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(message)}',
    );
  }

  String? get _digits {
    final digits = phone?.replaceAll(RegExp('[^0-9]'), '') ?? '';
    return digits.isEmpty ? null : digits;
  }

  Json toJson() => {
    'placeId': placeId,
    'title': title,
    'address': address,
    'lat': lat,
    'lng': lng,
    'phone': phone,
    'categories': categories,
  };

  @override
  List<Object?> get props => [
    placeId,
    title,
    address,
    lat,
    lng,
    phone,
    categories,
  ];
}

/// A place along a lost window (FR-7.1): how far it is from the path, how
/// long the user spent near it and its A4 estimate (FR-8.1). Stored as the
/// LostCase's candidate snapshot.
@immutable
class PlaceCandidate with ValueEquality {
  const PlaceCandidate({
    required this.place,
    required this.distanceM,
    required this.nearby,
    required this.estimate,
  });

  factory PlaceCandidate.fromJson(Json json) => PlaceCandidate(
    place: Place.fromJson(json),
    distanceM: json.number('distanceM'),
    nearby: Duration(seconds: json.number('nearbyS').round()),
    // Snapshots saved before A4 (M6) have no estimate.
    estimate: json.numberOrNull('estimate') ?? 0,
  );

  final Place place;
  final double distanceM;
  final Duration nearby;

  /// A4 (FR-8.1): this candidate's share of all the scores, 0..1.
  final double estimate;

  Json toJson() => {
    ...place.toJson(),
    'distanceM': distanceM,
    'nearbyS': nearby.inSeconds,
    'estimate': estimate,
  };

  @override
  List<Object?> get props => [place, distanceM, nearby, estimate];
}
