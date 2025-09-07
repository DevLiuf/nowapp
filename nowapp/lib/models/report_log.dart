class ReportLog {
  final int? id;
  final String userUuid8; // 사용자의 8자리 코드
  final String reportTitle; // 보고서 제목
  final DateTime timestamp; // 생성 시간
  final bool success; // 성공 여부
  final String message; // 결과 메시지

  ReportLog({
    this.id,
    required this.userUuid8,
    required this.reportTitle,
    required this.timestamp,
    required this.success,
    required this.message,
  });

  factory ReportLog.fromJson(Map<String, dynamic> json) {
    return ReportLog(
      id: json['id'],
      userUuid8: json['user_uuid8'] ?? '',
      reportTitle: json['report_title'] ?? '',
      timestamp: DateTime.parse(json['timestamp']),
      success: json['success'] ?? false,
      message: json['message'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'user_uuid8': userUuid8,
      'report_title': reportTitle,
      'timestamp': timestamp.toIso8601String(),
      'success': success,
      'message': message,
    };
  }
} 