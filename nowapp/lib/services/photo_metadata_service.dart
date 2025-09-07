import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/photo_metadata.dart';

class PhotoMetadataService {
  static PhotoMetadataService? _instance;
  static PhotoMetadataService get instance => 
      _instance ??= PhotoMetadataService._();
  
  PhotoMetadataService._();
  
  static const String _metadataKey = 'photo_metadata';
  static const String _galleryIndexKey = 'gallery_index';

  // 사진 메타데이터 저장
  Future<void> savePhotoMetadata(PhotoMetadata metadata) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final allMetadata = await getAllPhotoMetadata();
      
      // 기존 메타데이터가 있으면 업데이트, 없으면 추가
      final existingIndex = allMetadata.indexWhere((m) => m.id == metadata.id);
      if (existingIndex >= 0) {
        allMetadata[existingIndex] = metadata;
      } else {
        allMetadata.add(metadata);
      }
      
      // JSON으로 변환하여 저장
      final metadataList = allMetadata.map((m) => m.toJson()).toList();
      await prefs.setString(_metadataKey, jsonEncode(metadataList));
      
      debugPrint('💾 메타데이터 저장 완료: ${metadata.fileName}');
    } catch (e) {
      debugPrint('❌ 메타데이터 저장 실패: $e');
    }
  }

  // 모든 사진 메타데이터 가져오기
  Future<List<PhotoMetadata>> getAllPhotoMetadata() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final metadataJson = prefs.getString(_metadataKey);
      
      if (metadataJson == null || metadataJson.isEmpty) {
        return [];
      }
      
      final metadataList = jsonDecode(metadataJson) as List;
      return metadataList
          .map((json) => PhotoMetadata.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('❌ 메타데이터 로드 실패: $e');
      return [];
    }
  }

  // 특정 사진 메타데이터 가져오기
  Future<PhotoMetadata?> getPhotoMetadata(String photoPath) async {
    try {
      final allMetadata = await getAllPhotoMetadata();
      try {
        return allMetadata.firstWhere(
          (metadata) => metadata.originalPath == photoPath,
        );
      } catch (e) {
        return null;
      }
    } catch (e) {
      debugPrint('❌ 특정 메타데이터 조회 실패: $e');
      return null;
    }
  }

  // 파일명으로 메타데이터 찾기
  Future<PhotoMetadata?> findByFileName(String fileName) async {
    try {
      final allMetadata = await getAllPhotoMetadata();
      try {
        return allMetadata.firstWhere(
          (metadata) => metadata.fileName == fileName,
        );
      } catch (e) {
        return null;
      }
    } catch (e) {
      debugPrint('❌ 파일명으로 메타데이터 조회 실패: $e');
      return null;
    }
  }

  // 해시값으로 메타데이터 찾기
  Future<PhotoMetadata?> findByHash(String fileHash) async {
    try {
      final allMetadata = await getAllPhotoMetadata();
      try {
        return allMetadata.firstWhere(
          (metadata) => metadata.fileHash == fileHash,
        );
      } catch (e) {
        return null;
      }
    } catch (e) {
      debugPrint('❌ 해시로 메타데이터 조회 실패: $e');
      return null;
    }
  }

  // 누락된 사진들 찾기
  Future<List<PhotoMetadata>> findMissingPhotos() async {
    try {
      final allMetadata = await getAllPhotoMetadata();
      final missingPhotos = <PhotoMetadata>[];
      
      for (final metadata in allMetadata) {
        if (!await metadata.exists()) {
          missingPhotos.add(metadata);
        }
      }
      
      debugPrint('🔍 누락된 사진 발견: ${missingPhotos.length}개');
      return missingPhotos;
    } catch (e) {
      debugPrint('❌ 누락된 사진 검색 실패: $e');
      return [];
    }
  }

  // 자동 사진 복원 시도
  Future<String?> autoRestorePhoto(PhotoMetadata metadata) async {
    try {
      debugPrint('🔄 자동 복원 시도: ${metadata.fileName}');
      
      // 1. 갤러리 경로에서 복원 시도
      if (metadata.galleryPath != null && await metadata.galleryExists()) {
        debugPrint('📱 갤러리에서 복원: ${metadata.galleryPath}');
        return metadata.galleryPath;
      }
      
      // 2. 백업 경로에서 복원 시도
      if (metadata.backupPath != null) {
        final backupFile = File(metadata.backupPath!);
        if (await backupFile.exists()) {
          debugPrint('📦 백업에서 복원: ${metadata.backupPath}');
          
          // 원본 디렉토리 생성
          final originalDir = Directory(metadata.originalPath).parent;
          if (!await originalDir.exists()) {
            await originalDir.create(recursive: true);
          }
          
          // 백업에서 원본으로 복사
          await backupFile.copy(metadata.originalPath);
          
          // 복원된 메타데이터 업데이트
          final restoredMetadata = metadata.copyWith(isRestored: true);
          await savePhotoMetadata(restoredMetadata);
          
          return metadata.originalPath;
        }
      }
      
      // 3. 해시 기반 갤러리 검색
      final galleryIndex = await _getGalleryIndex();
      final matchingGalleryPath = galleryIndex[metadata.fileHash];
      
      if (matchingGalleryPath != null) {
        final galleryFile = File(matchingGalleryPath);
        if (await galleryFile.exists()) {
          debugPrint('🔍 해시 매칭으로 갤러리에서 복원: $matchingGalleryPath');
          
          // 원본 디렉토리 생성
          final originalDir = Directory(metadata.originalPath).parent;
          if (!await originalDir.exists()) {
            await originalDir.create(recursive: true);
          }
          
          // 갤러리에서 원본으로 복사
          await galleryFile.copy(metadata.originalPath);
          
          // 메타데이터 업데이트
          final restoredMetadata = metadata.copyWith(
            isRestored: true,
            galleryPath: matchingGalleryPath,
          );
          await savePhotoMetadata(restoredMetadata);
          
          return metadata.originalPath;
        }
      }
      
      debugPrint('❌ 자동 복원 실패: ${metadata.fileName}');
      return null;
    } catch (e) {
      debugPrint('💥 자동 복원 오류: $e');
      return null;
    }
  }

  // 갤러리 인덱스에 추가
  Future<void> addToGalleryIndex(String galleryPath, String fileHash) async {
    try {
      final galleryIndex = await _getGalleryIndex();
      galleryIndex[fileHash] = galleryPath;
      await _saveGalleryIndex(galleryIndex);
      
      debugPrint('📱 갤러리 인덱스 추가: $fileHash -> $galleryPath');
    } catch (e) {
      debugPrint('❌ 갤러리 인덱스 추가 실패: $e');
    }
  }

  // 수동 사진 선택 요청
  Future<String?> requestManualPhotoSelection(PhotoMetadata metadata) async {
    try {
      debugPrint('👆 수동 사진 선택 요청: ${metadata.fileName}');
      
      // 여기서는 실제로는 UI를 통해 사용자가 갤러리에서 선택하도록 해야 함
      // 현재는 기본적인 복원 로직만 제공
      
      // 백업에서 복원 시도
      if (metadata.backupPath != null) {
        final backupFile = File(metadata.backupPath!);
        if (await backupFile.exists()) {
          final originalDir = Directory(metadata.originalPath).parent;
          if (!await originalDir.exists()) {
            await originalDir.create(recursive: true);
          }
          
          await backupFile.copy(metadata.originalPath);
          
          final restoredMetadata = metadata.copyWith(isRestored: true);
          await savePhotoMetadata(restoredMetadata);
          
          return metadata.originalPath;
        }
      }
      
      return null;
    } catch (e) {
      debugPrint('💥 수동 사진 선택 오류: $e');
      return null;
    }
  }

  // 모든 누락된 사진 복원 시도
  Future<Map<String, dynamic>> restoreAllMissingPhotos() async {
    try {
      debugPrint('🚀 모든 누락된 사진 복원 시작');
      
      final missingPhotos = await findMissingPhotos();
      final total = missingPhotos.length;
      int restored = 0;
      int failed = 0;
      
      for (final metadata in missingPhotos) {
        final restoredPath = await autoRestorePhoto(metadata);
        if (restoredPath != null) {
          restored++;
          debugPrint('✅ 복원 성공: ${metadata.fileName}');
        } else {
          failed++;
          debugPrint('❌ 복원 실패: ${metadata.fileName}');
        }
      }
      
      debugPrint('📊 복원 완료 - 전체: $total, 성공: $restored, 실패: $failed');
      
      return {
        'total': total,
        'restored': restored,
        'failed': failed,
      };
    } catch (e) {
      debugPrint('💥 전체 복원 오류: $e');
      return {
        'total': 0,
        'restored': 0,
        'failed': 0,
      };
    }
  }

  // 메타데이터 정리 (존재하지 않는 파일의 메타데이터 제거)
  Future<void> cleanupMetadata() async {
    try {
      debugPrint('🧹 메타데이터 정리 시작');
      
      final allMetadata = await getAllPhotoMetadata();
      final validMetadata = <PhotoMetadata>[];
      
      for (final metadata in allMetadata) {
        // 원본 파일이 존재하거나 갤러리 파일이 존재하면 유지
        if (await metadata.exists() || await metadata.galleryExists()) {
          validMetadata.add(metadata);
        } else {
          debugPrint('🗑️ 유효하지 않은 메타데이터 제거: ${metadata.fileName}');
        }
      }
      
      // 정리된 메타데이터 저장
      final prefs = await SharedPreferences.getInstance();
      final metadataList = validMetadata.map((m) => m.toJson()).toList();
      await prefs.setString(_metadataKey, jsonEncode(metadataList));
      
      debugPrint('✅ 메타데이터 정리 완료: ${allMetadata.length} -> ${validMetadata.length}');
    } catch (e) {
      debugPrint('❌ 메타데이터 정리 실패: $e');
    }
  }

  // 갤러리 인덱스 가져오기
  Future<Map<String, String>> _getGalleryIndex() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final indexJson = prefs.getString(_galleryIndexKey);
      
      if (indexJson == null || indexJson.isEmpty) {
        return {};
      }
      
      final indexMap = jsonDecode(indexJson) as Map<String, dynamic>;
      return indexMap.map((key, value) => MapEntry(key, value as String));
    } catch (e) {
      debugPrint('❌ 갤러리 인덱스 로드 실패: $e');
      return {};
    }
  }

  // 갤러리 인덱스 저장
  Future<void> _saveGalleryIndex(Map<String, String> galleryIndex) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_galleryIndexKey, jsonEncode(galleryIndex));
    } catch (e) {
      debugPrint('❌ 갤러리 인덱스 저장 실패: $e');
    }
  }
} 