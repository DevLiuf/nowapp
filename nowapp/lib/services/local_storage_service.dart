import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import '../models/user.dart';
import '../models/apartment.dart';
import '../models/defect.dart';
import '../models/equipment_inspection.dart';

class LocalStorageService {
  static LocalStorageService? _instance;
  static LocalStorageService get instance => _instance ??= LocalStorageService._();
  
  LocalStorageService._();

  static const String _userKey = 'current_user';
  static const String _isLoggedInKey = 'is_logged_in';
  static const String _apartmentsKey = 'local_apartments';
  static const String _defectsPrefix = 'defects_';
  static const String _equipmentInspectionPrefix = 'equipment_inspection_';
  static const String _lastSyncKey = 'last_sync_time';
  static const String _offlineModeKey = 'offline_mode';

  // 사용자 정보 저장
  Future<void> saveUser(AppUser user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
    await prefs.setBool(_isLoggedInKey, true);
  }

  // 사용자 정보 조회
  Future<AppUser?> getUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString(_userKey);
    
    if (userJson != null) {
      return AppUser.fromJson(jsonDecode(userJson));
    }
    return null;
  }

  // 로그인 상태 확인
  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_isLoggedInKey) ?? false;
  }

  // 로그아웃
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    await prefs.setBool(_isLoggedInKey, false);
  }

  // 일반 데이터 저장
  Future<void> saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  // 일반 데이터 조회
  Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  // 일반 데이터 삭제
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  // === 아파트 데이터 관리 ===
  
  // 아파트 목록 로컬 저장
  Future<void> saveApartments(List<Apartment> apartments) async {
    final prefs = await SharedPreferences.getInstance();
    final apartmentsJson = apartments.map((apt) => apt.toJson()).toList();
    await prefs.setString(_apartmentsKey, jsonEncode(apartmentsJson));
    await _updateLastSyncTime();
  }

  // 아파트 목록 로컬 불러오기
  Future<List<Apartment>> getApartments() async {
    final prefs = await SharedPreferences.getInstance();
    final apartmentsJson = prefs.getString(_apartmentsKey);
    
    if (apartmentsJson != null) {
      final List<dynamic> decoded = jsonDecode(apartmentsJson);
      return decoded.map((apt) => Apartment.fromJson(apt)).toList();
    }
    return [];
  }

  // === 공간 리스트 관리 ===
  
  // 특정 아파트의 공간 리스트에 공간 추가
  Future<void> addSpaceToApartment(String apartmentId, String spaceName) async {
    debugPrint('🏠 LocalStorage.addSpaceToApartment 호출: 아파트=$apartmentId, 공간=$spaceName');
    
    final apartments = await getApartments();
    final apartmentIndex = apartments.indexWhere((apt) => apt.id == apartmentId);
    
    if (apartmentIndex >= 0) {
      final apartment = apartments[apartmentIndex];
      final updatedSpaces = List<String>.from(apartment.spaces);
      
      // 중복 체크
      if (!updatedSpaces.contains(spaceName)) {
        updatedSpaces.add(spaceName);
        debugPrint('➕ 공간 추가됨: $spaceName (총 ${updatedSpaces.length}개)');
        
        // 아파트 객체 업데이트
        final updatedApartment = Apartment(
          id: apartment.id,
          complexName: apartment.complexName,
          dong: apartment.dong,
          ho: apartment.ho,
          type: apartment.type,
          ownerName: apartment.ownerName,
          phoneNumber: apartment.phoneNumber,
          floorPlanImage: apartment.floorPlanImage,
          inspectionDate: apartment.inspectionDate,
          createdAt: apartment.createdAt,
          spaces: updatedSpaces,
        );
        
        apartments[apartmentIndex] = updatedApartment;
        await saveApartments(apartments);
        
        debugPrint('✅ 공간 리스트 저장 완료: ${updatedSpaces.join(', ')}');
      } else {
        debugPrint('⚠️ 공간이 이미 존재함: $spaceName');
      }
    } else {
      debugPrint('❌ 아파트를 찾을 수 없음: $apartmentId');
    }
  }

  // 특정 아파트의 공간 리스트 조회
  Future<List<String>> getApartmentSpaces(String apartmentId) async {
    debugPrint('🔍 LocalStorage.getApartmentSpaces 호출: 아파트=$apartmentId');
    
    final apartments = await getApartments();
    final apartment = apartments.firstWhere(
      (apt) => apt.id == apartmentId,
      orElse: () => Apartment(
        id: '',
        complexName: '',
        dong: '',
        ho: '',
        type: '',
        ownerName: '',
        phoneNumber: '',
        inspectionDate: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );
    
    if (apartment.id.isNotEmpty) {
      debugPrint('✅ 공간 리스트 조회 완료: ${apartment.spaces.join(', ')}');
      return apartment.spaces;
    } else {
      debugPrint('❌ 아파트를 찾을 수 없음: $apartmentId');
      return [];
    }
  }

  // === 하자 데이터 관리 ===
  
  // 특정 아파트의 하자 목록 로컬 저장
  Future<void> saveDefects(String apartmentId, List<Defect> defects) async {
    debugPrint('💾 LocalStorage.saveDefects 호출: 아파트=$apartmentId, 하자 수=${defects.length}개');
    for (int i = 0; i < defects.length; i++) {
      debugPrint('  저장할 하자 ${i + 1}: Order=${defects[i].orderIndex}, ID=${defects[i].id}, 내용=${defects[i].content}');
    }
    
    final prefs = await SharedPreferences.getInstance();
    final defectsJson = defects.map((defect) => defect.toJson()).toList();
    await prefs.setString('$_defectsPrefix$apartmentId', jsonEncode(defectsJson));
    await _updateLastSyncTime();
    
    debugPrint('✅ LocalStorage.saveDefects 완료: ${defects.length}개 저장됨');
  }

  // 특정 아파트의 하자 목록 로컬 불러오기
  Future<List<Defect>> getDefects(String apartmentId) async {
    debugPrint('🔍 LocalStorage.getDefects 호출: 아파트=$apartmentId');
    
    final prefs = await SharedPreferences.getInstance();
    final defectsJson = prefs.getString('$_defectsPrefix$apartmentId');
    
    if (defectsJson != null) {
      final List<dynamic> decoded = jsonDecode(defectsJson);
      final defects = decoded.map((defect) => Defect.fromJson(defect)).toList();
      
      debugPrint('✅ LocalStorage.getDefects 결과: ${defects.length}개');
      for (int i = 0; i < defects.length; i++) {
        debugPrint('  불러온 하자 ${i + 1}: Order=${defects[i].orderIndex}, ID=${defects[i].id}, 내용=${defects[i].content}');
      }
      
      return defects;
    }
    
    debugPrint('📭 LocalStorage.getDefects 결과: 저장된 데이터 없음');
    return [];
  }

  // 하자 데이터 추가/업데이트
  Future<void> saveDefect(Defect defect) async {
    debugPrint('💾 LocalStorage.saveDefect 호출: 하자 ID=${defect.id}, Order=${defect.orderIndex}, 내용=${defect.content}');
    
    final defects = await getDefects(defect.apartmentId);
    debugPrint('📋 기존 하자 목록: ${defects.length}개');
    
    final existingIndex = defects.indexWhere((d) => d.id == defect.id);
    
    if (existingIndex >= 0) {
      debugPrint('🔄 기존 하자 업데이트: 인덱스=$existingIndex');
      defects[existingIndex] = defect;
    } else {
      debugPrint('➕ 새 하자 추가: 총 ${defects.length + 1}개가 됨');
      defects.add(defect);
    }
    
    debugPrint('💾 최종 하자 목록: ${defects.length}개');
    for (int i = 0; i < defects.length; i++) {
      debugPrint('  최종 하자 ${i + 1}: Order=${defects[i].orderIndex}, ID=${defects[i].id}, 내용=${defects[i].content}');
    }
    
    await saveDefects(defect.apartmentId, defects);
  }

  // 하자 데이터 삭제
  Future<void> deleteDefect(String apartmentId, String defectId) async {
    final defects = await getDefects(apartmentId);
    defects.removeWhere((d) => d.id == defectId);
    await saveDefects(apartmentId, defects);
  }

  // === 사진 관리 ===
  
  // 로컬 사진 디렉토리 경로 가져오기
  Future<String> getLocalPhotosDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory('${appDir.path}/photos');
    
    if (!await photosDir.exists()) {
      await photosDir.create(recursive: true);
    }
    
    return photosDir.path;
  }

  // 로컬에 저장된 사진 목록 가져오기
  Future<List<File>> getLocalPhotos() async {
    try {
      final photosDir = await getLocalPhotosDirectory();
      final directory = Directory(photosDir);
      
      if (await directory.exists()) {
        final files = await directory.list().toList();
        return files
            .where((file) => file is File && 
                   (file.path.endsWith('.jpg') || 
                    file.path.endsWith('.jpeg') ||
                    file.path.endsWith('.png')))
            .cast<File>()
            .toList();
      }
    } catch (e) {
      print('로컬 사진 목록 가져오기 실패: $e');
    }
    return [];
  }

  // 특정 아파트의 사진들만 필터링
  Future<List<File>> getApartmentPhotos(String apartmentName, String dong, String ho) async {
    final allPhotos = await getLocalPhotos();
    final filterKeyword = '${apartmentName}_${dong}동_${ho}호';
    
    return allPhotos.where((photo) => 
        photo.path.contains(filterKeyword)).toList();
  }

  // === 오프라인 모드 관리 ===
  
  // 오프라인 모드 설정
  Future<void> setOfflineMode(bool isOffline) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offlineModeKey, isOffline);
  }

  // 오프라인 모드 확인
  Future<bool> isOfflineMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_offlineModeKey) ?? false;
  }

  // === 동기화 관리 ===
  
  // 마지막 동기화 시간 업데이트
  Future<void> _updateLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncKey, DateTime.now().millisecondsSinceEpoch);
  }

  // 마지막 동기화 시간 가져오기
  Future<DateTime?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastSyncKey);
    return timestamp != null ? DateTime.fromMillisecondsSinceEpoch(timestamp) : null;
  }

  // 동기화가 필요한지 확인 (예: 30분 이상 지났으면 동기화 필요)
  Future<bool> needsSync() async {
    final lastSync = await getLastSyncTime();
    if (lastSync == null) return true;
    
    final now = DateTime.now();
    final difference = now.difference(lastSync);
    return difference.inMinutes > 30;
  }

  // === 전체 로컬 데이터 초기화 ===
  
  // 모든 로컬 하자 데이터 삭제
  Future<void> clearAllLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    
    for (final key in keys) {
      if (key.startsWith(_defectsPrefix) || 
          key == _apartmentsKey || 
          key == _lastSyncKey) {
        await prefs.remove(key);
      }
    }
  }

  // 로컬 사진 파일들 삭제
  Future<void> clearLocalPhotos() async {
    try {
      final photosDir = await getLocalPhotosDirectory();
      final directory = Directory(photosDir);
      
      if (await directory.exists()) {
        await directory.delete(recursive: true);
        // 디렉토리 다시 생성
        await directory.create(recursive: true);
      }
    } catch (e) {
      print('로컬 사진 삭제 실패: $e');
    }
  }

  // === 데이터 통계 ===
  
  // 로컬 저장된 데이터 통계
  Future<Map<String, int>> getLocalDataStats() async {
    final apartments = await getApartments();
    final photos = await getLocalPhotos();
    
    int totalDefects = 0;
    for (final apartment in apartments) {
      final defects = await getDefects(apartment.id);
      totalDefects += defects.length;
    }
    
    return {
      'apartments': apartments.length,
      'defects': totalDefects,
      'photos': photos.length,
    };
  }

  // === 장비점검 데이터 관리 ===
  
  // 장비점검 저장
  Future<void> saveEquipmentInspection(EquipmentInspection inspection) async {
    debugPrint('💾 LocalStorageService.saveEquipmentInspection 호출');
    debugPrint('  아파트 ID: ${inspection.apartmentId}');
    debugPrint('  점검공간: ${inspection.inspectionSpaces.join(", ")}');
    debugPrint('  바닥구배: ${inspection.floorDrainageSpaces.join(", ")}');
    
    final prefs = await SharedPreferences.getInstance();
    final key = '$_equipmentInspectionPrefix${inspection.apartmentId}';
    final jsonData = jsonEncode(inspection.toJson());
    
    debugPrint('  저장 키: $key');
    debugPrint('  저장 데이터 크기: ${jsonData.length} chars');
    
    await prefs.setString(key, jsonData);
    
    // 저장 검증
    final savedData = prefs.getString(key);
    debugPrint('✅ LocalStorageService 장비점검 저장 완료: ${savedData != null ? "성공" : "실패"}');
  }

  // 장비점검 조회
  Future<EquipmentInspection?> getEquipmentInspection(String apartmentId) async {
    debugPrint('🔍 LocalStorageService.getEquipmentInspection 호출');
    debugPrint('  아파트 ID: $apartmentId');
    
    final prefs = await SharedPreferences.getInstance();
    final key = '$_equipmentInspectionPrefix$apartmentId';
    final inspectionJson = prefs.getString(key);
    
    debugPrint('  조회 키: $key');
    debugPrint('  조회 결과: ${inspectionJson != null ? "데이터 있음 (${inspectionJson.length} chars)" : "데이터 없음"}');
    
    if (inspectionJson != null) {
      try {
        final inspection = EquipmentInspection.fromJson(jsonDecode(inspectionJson));
        debugPrint('✅ 장비점검 조회 성공:');
        debugPrint('  점검공간: ${inspection.inspectionSpaces.join(", ")}');
        debugPrint('  바닥구배: ${inspection.floorDrainageSpaces.join(", ")}');
        return inspection;
      } catch (e) {
        debugPrint('💥 장비점검 JSON 파싱 오류: $e');
        return null;
      }
    }
    
    debugPrint('📭 저장된 장비점검 데이터 없음');
    return null;
  }

  // 장비점검 삭제
  Future<void> deleteEquipmentInspection(String apartmentId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_equipmentInspectionPrefix$apartmentId';
    await prefs.remove(key);
  }

  // 모든 장비점검 데이터 조회
  Future<List<EquipmentInspection>> getAllEquipmentInspections() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    
    final inspections = <EquipmentInspection>[];
    
    for (final key in keys) {
      if (key.startsWith(_equipmentInspectionPrefix)) {
        final inspectionJson = prefs.getString(key);
        if (inspectionJson != null) {
          try {
            final inspection = EquipmentInspection.fromJson(jsonDecode(inspectionJson));
            inspections.add(inspection);
          } catch (e) {
            print('장비점검 데이터 파싱 실패: $e');
          }
        }
      }
    }
    
    return inspections;
  }

  // 화면 이동시 시간 체크
  Future<bool> checkTimeAccess() async {
    try {
      final user = await getUser();
      if (user == null) {
        debugPrint('❌ 사용자 정보 없음 - 로그인 필요');
        return false;
      }
      
      final isAllowed = user.isLoginAllowed();
      debugPrint('⏰ 시간 접근 체크: ${user.name} - ${isAllowed ? '허용' : '거부'}');
      debugPrint('⏰ 시간 상태: ${user.getTimeStatus()}');
      
      return isAllowed;
    } catch (e) {
      debugPrint('💥 시간 체크 중 오류: $e');
      return false;
    }
  }

  // 시간 만료시 자동 로그아웃
  Future<void> logoutIfExpired() async {
    try {
      final user = await getUser();
      if (user != null && !user.isLoginAllowed()) {
        debugPrint('⏰ 시간 만료로 자동 로그아웃 실행');
        await logout();
      }
    } catch (e) {
      debugPrint('💥 자동 로그아웃 체크 중 오류: $e');
    }
  }
} 