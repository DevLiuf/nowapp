class EquipmentInspection {
  final String id;
  final String apartmentId;
  final DateTime inspectionDate;
  final List<String> inspectionSpaces; // 점검 공간들
  final List<String> floorDrainageSpaces; // 바닥구배 점검공간들
  final Map<String, double> hchoValues; // HCHO 측정값들
  final Map<String, double> tvocValues; // TVOC 측정값들
  final double radonValue; // 라돈 측정값
  final DateTime createdAt;

  EquipmentInspection({
    required this.id,
    required this.apartmentId,
    required this.inspectionDate,
    required this.inspectionSpaces,
    required this.floorDrainageSpaces,
    required this.hchoValues,
    required this.tvocValues,
    required this.radonValue,
    required this.createdAt,
  });

  factory EquipmentInspection.fromJson(Map<String, dynamic> json) {
    return EquipmentInspection(
      id: json['id'] ?? '',
      apartmentId: json['apartment_id'] ?? '',
      inspectionDate: DateTime.parse(json['inspection_date']),
      inspectionSpaces: List<String>.from(json['inspection_spaces'] ?? []),
      floorDrainageSpaces: List<String>.from(json['floor_drainage_spaces'] ?? []),
      hchoValues: Map<String, double>.from(json['hcho_values'] ?? {}),
      tvocValues: Map<String, double>.from(json['tvoc_values'] ?? {}),
      radonValue: (json['radon_value'] ?? 0.0).toDouble(),
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'apartment_id': apartmentId,
      'inspection_date': inspectionDate.toIso8601String(),
      'inspection_spaces': inspectionSpaces,
      'floor_drainage_spaces': floorDrainageSpaces,
      'hcho_values': hchoValues,
      'tvoc_values': tvocValues,
      'radon_value': radonValue,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

// 장비점검 공간 상수들
class InspectionSpaces {
  static const List<String> equipmentSpaces = [
    '현관',
    '거실',
    '주방',
    '침실1',
    '침실2',
    '침실3',
    '화장실1',
    '화장실2',
  ];

  static const List<String> floorDrainageSpaces = [
    '화장실1',
    '화장실2',
    '발코니1',
  ];
} 