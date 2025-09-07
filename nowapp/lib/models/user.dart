class AppUser {
  final String id; // uuid
  final String name; // 사용자 이름
  final String uuid8; // 8자리 로그인 코드
  final DateTime? allowedFrom; // 로그인 허용 시작 시간
  final DateTime? allowedTo; // 로그인 허용 종료 시간

  AppUser({
    required this.id,
    required this.name,
    required this.uuid8,
    this.allowedFrom,
    this.allowedTo,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      uuid8: json['uuid8'] ?? '',
      allowedFrom: json['allowed_from'] != null 
          ? DateTime.parse(json['allowed_from']) 
          : null,
      allowedTo: json['allowed_to'] != null 
          ? DateTime.parse(json['allowed_to']) 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'uuid8': uuid8,
      'allowed_from': allowedFrom?.toIso8601String(),
      'allowed_to': allowedTo?.toIso8601String(),
    };
  }

  // 로그인 허용 상태 확인 (allowed_to 시간 체크)
  bool isLoginAllowed() {
    final now = DateTime.now();
    
    // allowedFrom 체크
    if (allowedFrom != null && now.isBefore(allowedFrom!)) {
      return false;
    }
    
    // allowedTo 체크
    if (allowedTo != null && now.isAfter(allowedTo!)) {
      return false;
    }
    
    return true;
  }
  
  // 허용 시간 정보 반환
  String getTimeStatus() {
    final now = DateTime.now();
    
    if (allowedFrom != null && now.isBefore(allowedFrom!)) {
      return '로그인 허용 시작: ${_formatDateTime(allowedFrom!)}';
    }
    
    if (allowedTo != null && now.isAfter(allowedTo!)) {
      return '로그인 허용 종료: ${_formatDateTime(allowedTo!)}';
    }
    
    return '로그인 허용됨';
  }
  
  // 시간 포맷팅
  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month.toString().padLeft(2, '0')}-${dateTime.day.toString().padLeft(2, '0')} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
} 