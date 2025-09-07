import 'dart:io';
import 'package:flutter/material.dart';
import 'photo_metadata_service.dart';
import 'camera_service.dart';

class AutoPhotoRestorationService {
  static AutoPhotoRestorationService? _instance;
  static AutoPhotoRestorationService get instance => 
      _instance ??= AutoPhotoRestorationService._();
  
  AutoPhotoRestorationService._();

  // 앱 시작 시 자동 복원 실행
  Future<void> performStartupRestoration() async {
    try {
      debugPrint('🚀 앱 시작 자동 사진 복원 시작');
      
      final results = await PhotoMetadataService.instance.restoreAllMissingPhotos();
      
      final total = results['total'] as int;
      final restored = results['restored'] as int;
      final failed = results['failed'] as int;
      
      if (total > 0) {
        debugPrint('📊 복원 결과: 전체 $total개 중 $restored개 복원, $failed개 실패');
        
        if (restored > 0) {
          debugPrint('✅ $restored개 사진이 자동으로 복원되었습니다');
        }
        
        if (failed > 0) {
          debugPrint('⚠️ $failed개 사진은 수동 복원이 필요합니다');
        }
      } else {
        debugPrint('✅ 누락된 사진이 없습니다');
      }
      
    } catch (e) {
      debugPrint('❌ 자동 복원 중 오류 발생: $e');
    }
  }

  // 특정 사진 경로의 복원 시도
  Future<String?> restoreSpecificPhoto(String photoPath) async {
    try {
      debugPrint('🔄 특정 사진 복원 시도: $photoPath');
      
      // 파일이 이미 존재하면 복원 불필요
      if (await File(photoPath).exists()) {
        debugPrint('✅ 파일이 이미 존재함: $photoPath');
        return photoPath;
      }
      
      // 메타데이터에서 찾기
      final metadata = await PhotoMetadataService.instance.getPhotoMetadata(photoPath);
      
      if (metadata != null) {
        debugPrint('📋 메타데이터 발견: ${metadata.fileName}');
        
        // 자동 복원 시도
        final restoredPath = await PhotoMetadataService.instance.autoRestorePhoto(metadata);
        
        if (restoredPath != null) {
          debugPrint('✅ 자동 복원 성공: $restoredPath');
          return restoredPath;
        } else {
          debugPrint('⚠️ 자동 복원 실패, 수동 선택 필요');
          return null;
        }
      } else {
        debugPrint('❌ 메타데이터를 찾을 수 없음: $photoPath');
        return null;
      }
      
    } catch (e) {
      debugPrint('❌ 특정 사진 복원 실패: $e');
      return null;
    }
  }

  // 여러 사진 경로들에 대한 복원 시도
  Future<Map<String, String?>> restoreMultiplePhotos(List<String> photoPaths) async {
    final results = <String, String?>{};
    
    for (final photoPath in photoPaths) {
      final restoredPath = await restoreSpecificPhoto(photoPath);
      results[photoPath] = restoredPath;
    }
    
    return results;
  }

  // UI에서 수동 복원 요청 처리
  Future<void> requestManualRestoration(
    BuildContext context, 
    String photoPath,
    Function(String?) onRestored,
  ) async {
    try {
      final metadata = await PhotoMetadataService.instance.getPhotoMetadata(photoPath);
      
      if (metadata == null) {
        // 메타데이터가 없는 경우 기본 복원 시도
        final fileName = photoPath.split('/').last;
        await _showRestorationDialog(context, fileName, () async {
          final restoredPath = await CameraService.instance.restorePhotoFromGallery(fileName);
          onRestored(restoredPath);
        });
        return;
      }
      
      await _showRestorationDialog(context, metadata.fileName, () async {
        // 먼저 자동 복원 시도
        final autoRestoredPath = await PhotoMetadataService.instance.autoRestorePhoto(metadata);
        
        if (autoRestoredPath != null) {
          onRestored(autoRestoredPath);
        } else {
          // 자동 복원 실패 시 수동 선택
          final manualRestoredPath = await PhotoMetadataService.instance
              .requestManualPhotoSelection(metadata);
          onRestored(manualRestoredPath);
        }
      });
      
    } catch (e) {
      debugPrint('❌ 수동 복원 요청 처리 실패: $e');
      onRestored(null);
    }
  }

  // 복원 다이얼로그 표시
  Future<void> _showRestorationDialog(
    BuildContext context,
    String fileName,
    VoidCallback onConfirm,
  ) async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.photo_library, color: Colors.blue),
              SizedBox(width: 8),
              Text('사진 복원'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('누락된 사진을 복원하시겠습니까?'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  fileName,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '갤러리에서 동일한 사진을 선택해주세요.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('취소'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                onConfirm();
              },
              icon: const Icon(Icons.photo_library),
              label: const Text('갤러리에서 선택'),
            ),
          ],
        );
      },
    );
  }

  // 복원 결과를 스낵바로 표시
  void showRestorationResult(
    BuildContext context, 
    Map<String, String?> results,
  ) {
    final total = results.length;
    final restored = results.values.where((path) => path != null).length;
    final failed = total - restored;
    
    String message;
    Color backgroundColor;
    IconData icon;
    
    if (failed == 0) {
      message = '모든 사진($total개)이 성공적으로 복원되었습니다!';
      backgroundColor = Colors.green;
      icon = Icons.check_circle;
    } else if (restored > 0) {
      message = '$restored개 복원, $failed개 실패';
      backgroundColor = Colors.orange;
      icon = Icons.warning;
    } else {
      message = '사진 복원에 실패했습니다';
      backgroundColor = Colors.red;
      icon = Icons.error;
    }
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: backgroundColor,
        duration: const Duration(seconds: 3),
        action: failed > 0 ? SnackBarAction(
          label: '수동 복원',
          textColor: Colors.white,
          onPressed: () {
            // 실패한 사진들에 대해 수동 복원 진행
            _handleFailedPhotos(context, results);
          },
        ) : null,
      ),
    );
  }

  // 실패한 사진들에 대한 수동 복원 처리
  void _handleFailedPhotos(
    BuildContext context, 
    Map<String, String?> results,
  ) {
    final failedPaths = results.entries
        .where((entry) => entry.value == null)
        .map((entry) => entry.key)
        .toList();
    
    debugPrint('🔧 수동 복원 시작: ${failedPaths.length}개 사진');
    
    // 첫 번째 실패한 사진부터 순서대로 복원 시도
    _restoreFailedPhotoSequentially(context, failedPaths, 0);
  }

  // 실패한 사진들을 순서대로 복원
  void _restoreFailedPhotoSequentially(
    BuildContext context,
    List<String> failedPaths,
    int index,
  ) {
    if (index >= failedPaths.length) {
      // 모든 복원 완료
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white),
              SizedBox(width: 8),
              Text('수동 복원이 완료되었습니다'),
            ],
          ),
          backgroundColor: Colors.green,
        ),
      );
      return;
    }
    
    final photoPath = failedPaths[index];
    requestManualRestoration(context, photoPath, (restoredPath) {
      if (restoredPath != null) {
        debugPrint('✅ 수동 복원 성공: $restoredPath');
      } else {
        debugPrint('❌ 수동 복원 실패: $photoPath');
      }
      
      // 다음 사진 복원 진행
      _restoreFailedPhotoSequentially(context, failedPaths, index + 1);
    });
  }

  // 메타데이터 정리 및 최적화
  Future<void> performMaintenance() async {
    try {
      debugPrint('🧹 사진 메타데이터 유지보수 시작');
      
      await PhotoMetadataService.instance.cleanupMetadata();
      
      debugPrint('✅ 메타데이터 유지보수 완료');
    } catch (e) {
      debugPrint('❌ 유지보수 실패: $e');
    }
  }
} 