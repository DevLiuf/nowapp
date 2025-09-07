class Apartment {
  final String id;
  final String complexName; // 단지명
  final String dong; // 동
  final String ho; // 호
  final String type; // 타입
  final String ownerName; // 세대주 성함
  final String phoneNumber; // 전화번호
  final String? floorPlanImage; // 건립평면 이미지
  final DateTime inspectionDate; // 검수날짜
  final DateTime createdAt;
  final List<String> spaces; // 공간 리스트

  Apartment({
    required this.id,
    required this.complexName,
    required this.dong,
    required this.ho,
    required this.type,
    required this.ownerName,
    required this.phoneNumber,
    this.floorPlanImage,
    required this.inspectionDate,
    required this.createdAt,
    this.spaces = const [],
  });

  factory Apartment.fromJson(Map<String, dynamic> json) {
    return Apartment(
      id: json['id'] ?? '',
      complexName: json['complex_name'] ?? '',
      dong: json['dong'] ?? '',
      ho: json['ho'] ?? '',
      type: json['type'] ?? '',
      ownerName: json['owner_name'] ?? '',
      phoneNumber: json['phone_number'] ?? '',
      floorPlanImage: json['floor_plan_image'],
      inspectionDate: DateTime.parse(json['inspection_date']),
      createdAt: DateTime.parse(json['created_at']),
      spaces: json['spaces'] != null ? List<String>.from(json['spaces']) : [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'complex_name': complexName,
      'dong': dong,
      'ho': ho,
      'type': type,
      'owner_name': ownerName,
      'phone_number': phoneNumber,
      'floor_plan_image': floorPlanImage,
      'inspection_date': inspectionDate.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'spaces': spaces,
    };
  }

  String get displayName => '$complexName $dong동 $ho호';
} 