import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../models/user.dart' as models;
import '../models/apartment.dart';
import '../models/defect.dart';
import '../models/equipment_inspection.dart';


class SupabaseService {
  static SupabaseService? _instance;
  static SupabaseService get instance => _instance ??= SupabaseService._();
  
  SupabaseService._();

  SupabaseClient get client => Supabase.instance.client;

  // Supabase 초기화
  static Future<void> initialize({
    required String url,
    required String anonKey,
  }) async {
    try {
      debugPrint('🚀 Supabase 초기화 시작');
      debugPrint('🌐 URL: $url');
      debugPrint('🔑 AnonKey: ${anonKey.substring(0, 20)}...');
      
      await Supabase.initialize(
        url: url,
        anonKey: anonKey,
      );
      
      debugPrint('✅ Supabase 초기화 성공!');
      debugPrint('🔗 실제 DB 연결 준비 완료');
      
    } catch (e) {
      debugPrint('💥 Supabase 초기화 실패: $e');
      debugPrint('📍 오류 타입: ${e.runtimeType}');
      rethrow;
    }
  }

  // 8자리 코드로 사용자 인증
  Future<models.AppUser?> authenticateWithCode(String uuid8) async {
    debugPrint('🔍 === Supabase 로그인 시작 ===');
    debugPrint('📱 입력된 코드: $uuid8');

    try {
      debugPrint('🔗 Supabase 연결 중...');
      
      final response = await client
          .from('users')
          .select()
          .eq('uuid8', uuid8)
          .maybeSingle();

      debugPrint('📊 Supabase 응답: ${response != null ? '데이터 있음' : '데이터 없음'}');

      if (response != null) {
        debugPrint('✅ 사용자 데이터 발견: ${response['name']}');
        final user = models.AppUser.fromJson(response);
        
        debugPrint('👤 사용자 정보:');
        debugPrint('  - 이름: ${user.name}');
        debugPrint('  - UUID8: ${user.uuid8}');
        debugPrint('  - ID: ${user.id}');
        
        // 로그인 허용 상태 확인
        if (!user.isLoginAllowed()) {
          debugPrint('❌ 로그인 허용 시간이 아님');
          debugPrint('⏰ 시간 상태: ${user.getTimeStatus()}');
          throw Exception('로그인 허용 시간이 아닙니다.\n${user.getTimeStatus()}');
        }

        debugPrint('✅ Supabase 로그인 성공!');
        return user;
      } else {
        debugPrint('❌ 해당 코드의 사용자를 찾을 수 없음: $uuid8');
        throw Exception('올바르지 않은 로그인 코드입니다.');
      }
    } catch (e) {
      debugPrint('💥 Supabase 연결 오류: $e');
      
      // 네트워크 오류 구분
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('SocketException')) {
        debugPrint('🌐 네트워크 연결 문제 감지');
        throw Exception('인터넷 연결을 확인해주세요.\n네트워크가 불안정하거나 연결되지 않았습니다.');
      } else {
        debugPrint('📍 기타 오류: ${e.runtimeType}');
        rethrow; // 다른 에러는 그대로 전달
      }
    }
  }

  // 아파트 목록 조회 (사용자별)
  Future<List<Apartment>> getApartments(String userId) async {
    try {
      debugPrint('🏠 아파트 목록 조회 시작 (사용자: $userId)');
      
      final response = await client
          .from('apartments')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      final apartments = (response as List)
          .map((json) => Apartment.fromJson(json))
          .toList();
          
      debugPrint('✅ 아파트 목록 조회 완료: ${apartments.length}개');
      return apartments;
    } catch (e) {
      debugPrint('💥 아파트 목록 조회 실패: $e');
      throw Exception('아파트 목록을 불러올 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 아파트 추가
  Future<Apartment?> createApartment(Apartment apartment, String userId) async {
    try {
      debugPrint('🏠 아파트 추가 시작: ${apartment.displayName}');
      
      final data = apartment.toJson();
      data['user_id'] = userId;
      
      final response = await client
          .from('apartments')
          .insert(data)
          .select()
          .single();

      final createdApartment = Apartment.fromJson(response);
      debugPrint('✅ 아파트 추가 완료: ${createdApartment.displayName}');
      return createdApartment;
    } catch (e) {
      debugPrint('💥 아파트 추가 실패: $e');
      throw Exception('아파트를 추가할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 아파트 수정
  Future<bool> updateApartment(Apartment apartment) async {
    try {
      debugPrint('🏠 아파트 수정 시작: ${apartment.displayName}');
      
      await client
          .from('apartments')
          .update(apartment.toJson())
          .eq('id', apartment.id);
          
      debugPrint('✅ 아파트 수정 완료: ${apartment.displayName}');
      return true;
    } catch (e) {
      debugPrint('💥 아파트 수정 실패: $e');
      throw Exception('아파트 정보를 수정할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 아파트 삭제
  Future<bool> deleteApartment(String apartmentId) async {
    try {
      debugPrint('🏠 아파트 삭제 시작: $apartmentId');
      
      await client
          .from('apartments')
          .delete()
          .eq('id', apartmentId);
          
      debugPrint('✅ 아파트 삭제 완료: $apartmentId');
      return true;
    } catch (e) {
      debugPrint('💥 아파트 삭제 실패: $e');
      throw Exception('아파트를 삭제할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 하자 목록 조회
  Future<List<Defect>> getDefects(String apartmentId) async {
    try {
      debugPrint('🔧 하자 목록 조회 시작 (아파트: $apartmentId)');
      
      final response = await client
          .from('defects')
          .select()
          .eq('apartment_id', apartmentId)
          .order('order_index', ascending: true);

      final defects = (response as List)
          .map((json) => Defect.fromJson(json))
          .toList();
          
      debugPrint('✅ 하자 목록 조회 완료: ${defects.length}개');
      return defects;
    } catch (e) {
      debugPrint('💥 하자 목록 조회 실패: $e');
      throw Exception('하자 목록을 불러올 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 하자 추가
  Future<Defect?> createDefect(Defect defect) async {
    try {
      debugPrint('🔧 하자 추가 시작: ${defect.content}');
      
      final response = await client
          .from('defects')
          .insert(defect.toJson())
          .select()
          .single();

      final createdDefect = Defect.fromJson(response);
      debugPrint('✅ 하자 추가 완료: ${createdDefect.content}');
      return createdDefect;
    } catch (e) {
      debugPrint('💥 하자 추가 실패: $e');
      throw Exception('하자를 추가할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 하자 수정
  Future<bool> updateDefect(Defect defect) async {
    try {
      debugPrint('🔧 하자 수정 시작: ${defect.content}');
      
      await client
          .from('defects')
          .update(defect.toJson())
          .eq('id', defect.id);
          
      debugPrint('✅ 하자 수정 완료: ${defect.content}');
      return true;
    } catch (e) {
      debugPrint('💥 하자 수정 실패: $e');
      throw Exception('하자 정보를 수정할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 하자 삭제
  Future<bool> deleteDefect(String defectId) async {
    try {
      debugPrint('🔧 하자 삭제 시작: $defectId');
      
      await client
          .from('defects')
          .delete()
          .eq('id', defectId);
          
      debugPrint('✅ 하자 삭제 완료: $defectId');
      return true;
    } catch (e) {
      debugPrint('💥 하자 삭제 실패: $e');
      throw Exception('하자를 삭제할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 장비점검 조회
  Future<EquipmentInspection?> getEquipmentInspection(String apartmentId) async {
    try {
      debugPrint('🔬 장비점검 조회 시작 (아파트: $apartmentId)');
      
      final response = await client
          .from('equipment_inspections')
          .select()
          .eq('apartment_id', apartmentId)
          .maybeSingle();

      if (response != null) {
        final inspection = EquipmentInspection.fromJson(response);
        debugPrint('✅ 장비점검 조회 완료');
        return inspection;
      } else {
        debugPrint('ℹ️ 저장된 장비점검 없음');
      return null;
      }
    } catch (e) {
      debugPrint('💥 장비점검 조회 실패: $e');
      throw Exception('장비점검 정보를 불러올 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // 장비점검 저장
  Future<EquipmentInspection?> saveEquipmentInspection(EquipmentInspection inspection) async {
    try {
      debugPrint('🔬 장비점검 저장 시작');
      
      final response = await client
          .from('equipment_inspections')
          .upsert(inspection.toJson())
          .select()
          .single();

      final savedInspection = EquipmentInspection.fromJson(response);
      debugPrint('✅ 장비점검 저장 완료');
      return savedInspection;
    } catch (e) {
      debugPrint('💥 장비점검 저장 실패: $e');
      throw Exception('장비점검 정보를 저장할 수 없습니다.\n네트워크 연결을 확인해주세요.');
    }
  }

  // === 보고서 로그 관리 ===
  
  /// 보고서 생성 로그를 저장합니다
  Future<bool> saveReportLog({
    required String userUuid8,
    required String reportTitle,
    required bool success,
    required String message,
  }) async {
    try {
      debugPrint('📝 보고서 로그 저장 시작');
      debugPrint('  사용자: $userUuid8');
      debugPrint('  제목: $reportTitle');
      debugPrint('  성공: $success');
      
      final data = {
        'user_uuid8': userUuid8,
        'report_title': reportTitle,
        'timestamp': DateTime.now().toIso8601String(),
        'success': success,
        'message': message,
      };

      debugPrint('🔗 Supabase insert 실행 중...');
      debugPrint('📊 저장할 데이터: $data');
      
      final response = await client.from('report_logs').insert(data).select();
      
      debugPrint('📊 Supabase 응답: $response');
      debugPrint('✅ 보고서 로그 저장 완료');
      return true;
      
    } catch (e) {
      debugPrint('💥 보고서 로그 저장 실패: $e');
      throw Exception('보고서 로그를 저장할 수 없습니다.\n네트워크 연결을 확인해주세요.');
  }
  }
} 