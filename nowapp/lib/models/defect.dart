class Defect {
  final String id;
  final String apartmentId;
  final String space; // 공간 (현관, 거실, 침실1 등)
  final String location; // 위치
  final String content; // 하자내용
  final String? closeUpPhoto; // 근경사진
  final String? widePhoto; // 원경사진
  final DateTime createdAt;
  final int orderIndex; // 하자 순서

  Defect({
    required this.id,
    required this.apartmentId,
    required this.space,
    required this.location,
    required this.content,
    this.closeUpPhoto,
    this.widePhoto,
    required this.createdAt,
    required this.orderIndex,
  });

  factory Defect.fromJson(Map<String, dynamic> json) {
    return Defect(
      id: json['id'] ?? '',
      apartmentId: json['apartment_id'] ?? '',
      space: json['space'] ?? '',
      location: json['location'] ?? '',
      content: json['content'] ?? '',
      closeUpPhoto: json['close_up_photo'],
      widePhoto: json['wide_photo'],
      createdAt: DateTime.parse(json['created_at']),
      orderIndex: json['order_index'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'apartment_id': apartmentId,
      'space': space,
      'location': location,
      'content': content,
      'close_up_photo': closeUpPhoto,
      'wide_photo': widePhoto,
      'created_at': createdAt.toIso8601String(),
      'order_index': orderIndex,
    };
  }
}

// 공간 선택용 상수
class DefectSpaces {
  static const List<String> spaces = [
    '현관',
    '거실',
    '침실1',
    '침실2',
    '침실3',
    '화장실',
    '주방',
    '팬트리',
  ];
} 