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
