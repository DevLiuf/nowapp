import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'local_storage_service.dart';
import 'supabase_service.dart';
import '../models/apartment.dart';
import '../models/defect.dart';
import '../models/equipment_inspection.dart';

class SyncService extends ChangeNotifier {
  static SyncService? _instance;
  static SyncService get instance => _instance ??= SyncService._();
  
  SyncService._();

  final LocalStorageService _localStorage = LocalStorageService.instance;
  final SupabaseService _supabaseService = SupabaseService.instance;
  final Connectivity _connectivity = Connectivity();
  
  bool _isOnline = false;
  bool _isSyncing = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  
  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  bool get isOffline => !_isOnline;

  // 서비스 초기화
  Future<void> initialize() async {
    await _checkConnectivity();
    _listenToConnectivityChanges();
  }

  // 연결 상태 확인
  Future<void> _checkConnectivity() async {
    try {
      final connectivityResults = await _connectivity.checkConnectivity();
      _updateConnectionStatus(connectivityResults);
    } catch (e) {
      debugPrint('연결 상태 확인 실패: $e');
      _isOnline = false;
      notifyListeners();
    }
  }

  // 연결 상태 변화 감지
  void _listenToConnectivityChanges() {
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(
      _updateConnectionStatus,
      onError: (error) {
        debugPrint('연결 상태 감지 오류: $error');
        _isOnline = false;
        notifyListeners();
      },
    );
  }

  // 연결 상태 업데이트
  void _updateConnectionStatus(List<ConnectivityResult> results) {
    final wasOnline = _isOnline;
    _isOnline = results.any((result) => 
        result != ConnectivityResult.none);
    
    // 오프라인에서 온라인으로 변경되었을 때 자동 동기화
    if (!wasOnline && _isOnline) {
      debugPrint('📶 온라인 상태로 변경됨 - 자동 동기화 시작');
      _autoSync();
    } else if (wasOnline && !_isOnline) {
      debugPrint('📵 오프라인 상태로 변경됨');
    }
    
    // 로컬 저장소에 오프라인 모드 상태 저장
    _localStorage.setOfflineMode(!_isOnline);
    
    notifyListeners();
  }

  // 자동 데이터 정리 (백그라운드에서 실행 - 서버 동기화 안함)
  Future<void> _autoSync() async {
    if (_isSyncing) return;
    
    try {
      await Future.delayed(const Duration(seconds: 2)); // 잠시 대기
      await syncAllData(); // 로컬 데이터 정리만 수행
    } catch (e) {
      debugPrint('자동 데이터 정리 실패: $e');
    }
  }

  // === 수동 동기화 ===
  
  // 데이터 동기화 (로컬 전용 - 서버 동기화 안함)
  Future<bool> syncAllData() async {
    if (_isSyncing) {
      debugPrint('이미 처리 중입니다.');
      return false;
    }

    _isSyncing = true;
    notifyListeners();

    try {
      debugPrint('📱 로컬 데이터 정리 시작... (서버 동기화 안함)');
      
      // 로컬 데이터만 사용 - 서버 동기화 제거
      debugPrint('📵 모든 데이터는 로컬 전용으로 서버 동기화 생략');
      debugPrint('🔐 서버는 로그인 인증 및 구글 드라이브 연결용으로만 사용');
      
      debugPrint('✅ 로컬 데이터 정리 완료 (서버 동기화 없음)');
      return true;
      
    } catch (e) {
      debugPrint('❌ 동기화 실패: $e');
      return false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  // 아파트 데이터 동기화 (사용 안함 - 로컬 전용)
  /*
  Future<void> _syncApartments() async {
    try {
      debugPrint('📋 아파트 데이터 동기화 중...');
      
      // 현재 사용자 정보 가져오기
      final currentUser = await _localStorage.getUser();
      if (currentUser == null) {
        throw Exception('로그인된 사용자 정보를 찾을 수 없습니다.');
      }
      
      // 로컬 데이터 먼저 가져오기
      final localApartments = await _localStorage.getApartments();
      debugPrint('📱 로컬 아파트 데이터: ${localApartments.length}개');
      
      // 서버에서 아파트 목록 가져오기
      final serverApartments = await _supabaseService.getApartments(currentUser.id);
      debugPrint('🌐 서버 아파트 데이터: ${serverApartments.length}개');
      
      // 데이터 병합: 로컬 데이터를 유지하고 서버 데이터 추가
      final mergedApartments = <String, Apartment>{};
      
      // 로컬 데이터 먼저 추가 (우선순위)
      for (final apartment in localApartments) {
        mergedApartments[apartment.id] = apartment;
      }
      
      // 서버 데이터 추가 (로컬에 없는 것만)
      for (final apartment in serverApartments) {
        if (!mergedApartments.containsKey(apartment.id)) {
          mergedApartments[apartment.id] = apartment;
        }
      }
      
      // 병합된 데이터 저장
      await _localStorage.saveApartments(mergedApartments.values.toList());
      
      debugPrint('✅ 아파트 데이터 동기화 완료: ${mergedApartments.length}개 (병합됨)');
    } catch (e) {
      debugPrint('❌ 아파트 데이터 동기화 실패: $e');
      rethrow;
    }
  }
  */

  // 모든 아파트의 하자 데이터 동기화 (사용 안함 - 로컬 전용)
  /*
  Future<void> _syncAllDefects() async {
    try {
      final apartments = await _localStorage.getApartments();
      
      for (final apartment in apartments) {
        await _syncDefectsForApartment(apartment.id);
      }
      
      debugPrint('✅ 모든 하자 데이터 동기화 완료');
    } catch (e) {
      debugPrint('❌ 하자 데이터 동기화 실패: $e');
      rethrow;
    }
  }
  */

  // 모든 아파트의 장비점검 데이터 동기화 (사용 안함 - 로컬 전용)
  /*
  Future<void> _syncAllEquipmentInspections() async {
    try {
      final apartments = await _localStorage.getApartments();
      
      for (final apartment in apartments) {
        await _syncEquipmentInspectionForApartment(apartment.id);
      }
      
      debugPrint('✅ 모든 장비점검 데이터 동기화 완료');
    } catch (e) {
      debugPrint('❌ 장비점검 데이터 동기화 실패: $e');
      rethrow;
    }
  }
  */

  // 특정 아파트의 장비점검 데이터 동기화 (사용 안함 - 로컬 전용)
  /*
  Future<void> _syncEquipmentInspectionForApartment(String apartmentId) async {
    try {
      debugPrint('🔧 아파트 $apartmentId 장비점검 데이터 동기화 중...');
      
      // 로컬 데이터 먼저 가져오기
      final localInspection = await _localStorage.getEquipmentInspection(apartmentId);
      debugPrint('📱 로컬 장비점검 데이터: ${localInspection != null ? '있음' : '없음'}');
      
      // 서버에서 장비점검 데이터 가져오기
      final serverInspection = await _supabaseService.getEquipmentInspection(apartmentId);
      debugPrint('🌐 서버 장비점검 데이터: ${serverInspection != null ? '있음' : '없음'}');
      
      // 데이터 병합: 로컬 데이터 우선
      if (localInspection != null) {
        // 로컬 데이터가 있으면 로컬 데이터 유지하고 서버에 업로드
        await _localStorage.saveEquipmentInspection(localInspection);
        
        if (serverInspection == null) {
          try {
            debugPrint('📤 새로운 장비점검 서버 업로드');
            await _supabaseService.saveEquipmentInspection(localInspection);
          } catch (e) {
            debugPrint('⚠️ 장비점검 업로드 실패: $e');
          }
        }
      } else if (serverInspection != null) {
        // 로컬에 없고 서버에만 있으면 로컬에 저장
        await _localStorage.saveEquipmentInspection(serverInspection);
      }
      
      debugPrint('✅ 아파트 $apartmentId 장비점검 데이터 동기화 완료');
    } catch (e) {
      debugPrint('❌ 아파트 $apartmentId 장비점검 데이터 동기화 실패: $e');
      rethrow;
    }
  }
  */

  // 특정 아파트의 하자 데이터 동기화 (사용 안함 - 로컬 전용)
  /*
  Future<void> _syncDefectsForApartment(String apartmentId) async {
    try {
      debugPrint('🏠 아파트 $apartmentId 하자 데이터 동기화 중...');
      
      // 로컬 데이터 먼저 가져오기
      final localDefects = await _localStorage.getDefects(apartmentId);
      debugPrint('📱 로컬 하자 데이터: ${localDefects.length}개');
      
      // 서버에서 하자 데이터 가져오기
      final serverDefects = await _supabaseService.getDefects(apartmentId);
      debugPrint('🌐 서버 하자 데이터: ${serverDefects.length}개');
      
      // 데이터 병합: 로컬 데이터를 유지하고 서버 데이터 추가
      final mergedDefects = <String, Defect>{};
      
      // 로컬 데이터 먼저 추가 (우선순위)
      for (final defect in localDefects) {
        mergedDefects[defect.id] = defect;
      }
      
      // 서버 데이터 추가 (로컬에 없는 것만)
      for (final defect in serverDefects) {
        if (!mergedDefects.containsKey(defect.id)) {
          mergedDefects[defect.id] = defect;
        }
      }
      
      // 병합된 데이터 저장
      final finalDefects = mergedDefects.values.toList();
      await _localStorage.saveDefects(apartmentId, finalDefects);
      
      // 로컬에만 있는 새로운 하자들을 서버에 업로드
      for (final defect in localDefects) {
        if (!serverDefects.any((d) => d.id == defect.id)) {
          try {
            debugPrint('📤 새로운 하자 서버 업로드: ${defect.content}');
            await _supabaseService.createDefect(defect);
          } catch (e) {
            debugPrint('⚠️ 하자 업로드 실패: $e');
          }
        }
      }
      
      debugPrint('✅ 아파트 $apartmentId 하자 데이터 동기화 완료: ${finalDefects.length}개 (병합됨)');
    } catch (e) {
      debugPrint('❌ 아파트 $apartmentId 하자 데이터 동기화 실패: $e');
      rethrow;
    }
  }
  */

  // === 데이터 로드 (로컬 전용) ===
  
  // 아파트 목록 가져오기 (로컬 전용)
  Future<List<Apartment>> getApartments() async {
    try {
      // 로컬에서만 가져오기 (서버 조회 안함)
      final localApartments = await _localStorage.getApartments();
      debugPrint('📱 로컬에서 아파트 데이터 로드: ${localApartments.length}개 (서버 조회 안함)');
      return localApartments;
      
    } catch (e) {
      debugPrint('❌ 아파트 데이터 로드 실패: $e');
      return [];
    }
  }

  // 하자 목록 가져오기 (로컬 전용)
  Future<List<Defect>> getDefects(String apartmentId) async {
    try {
      // 로컬에서만 가져오기 (서버 조회 안함)
      debugPrint('🔍 SyncService.getDefects 호출됨 (아파트 ID: $apartmentId) - 로컬 전용');
      final localDefects = await _localStorage.getDefects(apartmentId);
      
      debugPrint('📱 LocalStorage에서 반환된 하자 데이터: ${localDefects.length}개 (서버 조회 안함)');
      for (int i = 0; i < localDefects.length; i++) {
        debugPrint('  SyncService 하자 ${i + 1}: Order=${localDefects[i].orderIndex}, ID=${localDefects[i].id}, 내용=${localDefects[i].content}');
      }
      
      debugPrint('✅ SyncService에서 로컬 하자 데이터 반환: ${localDefects.length}개');
      return localDefects;
      
    } catch (e) {
      debugPrint('❌ 하자 데이터 로드 실패: $e');
      return [];
    }
  }

  // === 데이터 저장 (로컬 전용) ===
  
  // 아파트 데이터 저장 (로컬 전용)
  Future<bool> saveApartment(Apartment apartment) async {
    try {
      // 기존 아파트 목록 가져오기
      final apartments = await _localStorage.getApartments();
      debugPrint('📱 아파트 저장 시작: ${apartment.displayName} (기존 ${apartments.length}개)');
      
      // 기존 아파트 찾기 (ID 기준)
      final existingIndex = apartments.indexWhere((apt) => apt.id == apartment.id);
      
      if (existingIndex >= 0) {
        // 수정
        apartments[existingIndex] = apartment;
        debugPrint('🔄 기존 아파트 수정: ${apartment.displayName}');
      } else {
        // 새로 추가
        apartments.add(apartment);
        debugPrint('➕ 새 아파트 추가: ${apartment.displayName}');
      }
      
      // 전체 아파트 목록 저장 (로컬만)
      await _localStorage.saveApartments(apartments);
      debugPrint('✅ 아파트 로컬 저장 완료 (서버 저장 안함): 총 ${apartments.length}개');
      
      return true;
      
    } catch (e) {
      debugPrint('❌ 아파트 데이터 저장 실패: $e');
      return false;
    }
  }

  // 아파트 삭제 (로컬 전용 - 관련 하자와 장비점검도 함께 삭제)
  Future<bool> deleteApartment(String apartmentId) async {
    try {
      debugPrint('🗑️ 아파트 삭제 시작: $apartmentId (로컬 전용)');
      
      // 1. 먼저 해당 아파트의 모든 하자 삭제
      final defects = await getDefects(apartmentId);
      for (final defect in defects) {
        await deleteDefect(apartmentId, defect.id);
        debugPrint('🗑️ 관련 하자 삭제: ${defect.id} - ${defect.content}');
      }
      debugPrint('✅ 아파트 관련 하자 ${defects.length}개 삭제 완료');
      
      // 2. 장비점검 데이터 삭제
      try {
        await _localStorage.deleteEquipmentInspection(apartmentId);
        debugPrint('✅ 장비점검 데이터 삭제 완료: $apartmentId');
      } catch (e) {
        debugPrint('⚠️ 장비점검 삭제 실패 (계속 진행): $e');
      }
      
      // 3. 아파트 데이터 삭제
      final apartments = await _localStorage.getApartments();
      final updatedApartments = apartments.where((apt) => apt.id != apartmentId).toList();
      
      await _localStorage.saveApartments(updatedApartments);
      debugPrint('✅ 아파트 로컬 삭제 완료: $apartmentId');
      debugPrint('📊 남은 아파트: ${updatedApartments.length}개');
      
      return true;
    } catch (e) {
      debugPrint('❌ 아파트 삭제 실패: $e');
      return false;
    }
  }

  // 하자 데이터 저장 (로컬 전용)
  Future<bool> saveDefect(Defect defect) async {
    try {
      // 로컬에만 저장 (서버 저장 안함)
      await _localStorage.saveDefect(defect);
      debugPrint('📱 하자 데이터 로컬 저장 완료 (서버 저장 안함)');
      
      return true;
      
    } catch (e) {
      debugPrint('❌ 하자 데이터 저장 실패: $e');
      return false;
    }
  }

  // 하자 데이터 삭제 (로컬 전용)
  Future<bool> deleteDefect(String apartmentId, String defectId) async {
    try {
      // 로컬에서만 삭제 (서버 삭제 안함)
      await _localStorage.deleteDefect(apartmentId, defectId);
      debugPrint('📱 하자 데이터 로컬 삭제 완료 (서버 삭제 안함)');
      
      return true;
      
    } catch (e) {
      debugPrint('❌ 하자 데이터 삭제 실패: $e');
      return false;
    }
  }

  // === 상태 정보 ===
  
  // 동기화 상태 정보
  Future<Map<String, dynamic>> getSyncStatus() async {
    final lastSync = await _localStorage.getLastSyncTime();
    final needsSync = await _localStorage.needsSync();
    final stats = await _localStorage.getLocalDataStats();
    
    return {
      'isOnline': _isOnline,
      'isSyncing': _isSyncing,
      'lastSyncTime': lastSync,
      'needsSync': needsSync,
      'localStats': stats,
    };
  }

  // === 장비점검 데이터 관리 ===
  
  // 장비점검 저장 (로컬 전용 - 서버 저장 안함)
  Future<bool> saveEquipmentInspection(EquipmentInspection inspection) async {
    try {
      // SharedPreferences에만 저장 (서버 저장 제거)
      await _localStorage.saveEquipmentInspection(inspection);
      debugPrint('📱 장비점검 데이터 로컬 저장 완료 (서버 저장 안함)');
      
      return true;
      
    } catch (e) {
      debugPrint('❌ 장비점검 데이터 저장 실패: $e');
      return false;
    }
  }

  // 장비점검 조회 (로컬 전용 - 서버 조회 안함)
  Future<EquipmentInspection?> getEquipmentInspection(String apartmentId) async {
    try {
      // SharedPreferences에서만 조회 (서버 조회 제거)
      final localInspection = await _localStorage.getEquipmentInspection(apartmentId);
      debugPrint('📱 로컬에서 장비점검 데이터 로드: ${localInspection != null ? '성공' : '없음'} (서버 조회 안함)');
      
      return localInspection;
      
    } catch (e) {
      debugPrint('❌ 장비점검 데이터 조회 실패: $e');
      return null;
    }
  }

  // 서비스 종료
  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }
} 