// lib/models/address.dart
class Address {
  final int? id;
  final String displayName;
  final double latitude;
  final double longitude;
  final Map<String, dynamic>? addressDetails;
  final String? houseNumber;
  final String? road;
  final String? ward;
  final String? district;
  final String? city;
  final String? country;
  final String? postcode;

  Address({
    this.id,
    required this.displayName,
    required this.latitude,
    required this.longitude,
    this.addressDetails,
    this.houseNumber,
    this.road,
    this.ward,
    this.district,
    this.city,
    this.country,
    this.postcode,
  });

  factory Address.fromNominatimJson(Map<String, dynamic> json) {
    final address = json['address'] ?? {};

    return Address(
      displayName: json['display_name'] ?? '',
      latitude: double.tryParse(json['lat']?.toString() ?? '0') ?? 0.0,
      longitude: double.tryParse(json['lon']?.toString() ?? '0') ?? 0.0,
      addressDetails: address,
      houseNumber: address['house_number'],
      road: address['road'],
      ward: address['ward'] ?? address['suburb'] ?? address['neighbourhood'],
      district:
          address['district'] ?? address['city_district'] ?? address['borough'],
      city:
          address['city'] ?? address['town'] ?? address['village'] ?? 'Hà Nội',
      country: address['country'] ?? 'Việt Nam',
      postcode: address['postcode'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'displayName': displayName,
      'latitude': latitude,
      'longitude': longitude,
      'houseNumber': houseNumber,
      'road': road,
      'ward': ward,
      'district': district,
      'city': city,
      'country': country,
      'postcode': postcode,
    };
  }

  // THÊM METHOD copyWith Ở ĐÂY
  Address copyWith({
    int? id,
    String? displayName,
    double? latitude,
    double? longitude,
    Map<String, dynamic>? addressDetails,
    String? houseNumber,
    String? road,
    String? ward,
    String? district,
    String? city,
    String? country,
    String? postcode,
  }) {
    return Address(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      addressDetails: addressDetails ?? this.addressDetails,
      houseNumber: houseNumber ?? this.houseNumber,
      road: road ?? this.road,
      ward: ward ?? this.ward,
      district: district ?? this.district,
      city: city ?? this.city,
      country: country ?? this.country,
      postcode: postcode ?? this.postcode,
    );
  }

  String get formattedAddress {
    final parts = <String>[];
    if (houseNumber != null && houseNumber!.isNotEmpty) parts.add(houseNumber!);
    if (road != null && road!.isNotEmpty) parts.add(road!);
    if (ward != null && ward!.isNotEmpty) parts.add(ward!);
    if (district != null && district!.isNotEmpty) parts.add(district!);
    if (city != null && city!.isNotEmpty) parts.add(city!);
    if (country != null && country!.isNotEmpty) parts.add(country!);
    return parts.isNotEmpty ? parts.join(', ') : displayName;
  }

  String get shortAddress {
    final parts = <String>[];
    if (houseNumber != null && houseNumber!.isNotEmpty) parts.add(houseNumber!);
    if (road != null && road!.isNotEmpty) parts.add(road!);
    if (ward != null && ward!.isNotEmpty) parts.add(ward!);
    return parts.isNotEmpty ? parts.join(', ') : displayName.split(',').first;
  }

  bool get isInHanoi {
    return city?.toLowerCase().contains('hà nội') == true ||
        district?.toLowerCase().contains('hà nội') == true ||
        displayName.toLowerCase().contains('hà nội');
  }
}
