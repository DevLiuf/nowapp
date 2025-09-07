import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';
import '../models/photo_metadata.dart';
import 'photo_metadata_service.dart';
import 'package:gal/gal.dart';

class CameraService {
  static CameraService? _instance;
  static CameraService get instance => _instance ??= CameraService._();
  
  CameraService._();

  final ImagePicker _picker = ImagePicker();

  // 권한 요청
  Future<bool> requestPermissions() async {
    try {
      // iOS와 Android에서 다르게 처리
      if (Platform.isIOS) {
        final cameraStatus = await Permission.camera.status;
        final photosStatus = await Permission.photosAddOnly.status;
        
        debugPrint('📱 현재 권한 상태 - 카메라: $cameraStatus, 사진: $photosStatus');
        
        // 이미 권한이 있는 경우
        if (cameraStatus.isGranted && (photosStatus.isGranted || photosStatus.isLimited)) {
          return true;
        }
        
        // permanentlyDenied 상태인 경우는 설정으로 안내
        if (cameraStatus.isPermanentlyDenied || photosStatus.isPermanentlyDenied) {
          debugPrint('⚠️ 권한이 영구적으로 거부됨 - 설정으로 안내 필요');
          return false;
        }
        
        // 권한이 없는 경우 요청
        debugPrint('🔄 권한 요청 중...');
        
        final newCameraStatus = await Permission.camera.request();
        final newPhotosStatus = await Permission.photosAddOnly.request();
        
        debugPrint('📱 요청 후 권한 상태 - 카메라: $newCameraStatus, 사진: $newPhotosStatus');
        
        return newCameraStatus.isGranted && 
               (newPhotosStatus.isGranted || newPhotosStatus.isLimited);
      } else {
        // Android - API 레벨에 따라 다른 권한 처리
        final cameraStatus = await Permission.camera.status;
        
        // Android 13+ (API 33+)에서는 READ_MEDIA_IMAGES 권한 사용
        PermissionStatus mediaStatus;
        if (await _isAndroid13OrHigher()) {
          mediaStatus = await Permission.photos.status;
        } else {
          mediaStatus = await Permission.storage.status;
        }
        
        debugPrint('🤖 Android 권한 상태 - 카메라: $cameraStatus, 미디어: $mediaStatus');
        
        // 이미 모든 권한이 있는 경우
        if (cameraStatus.isGranted && mediaStatus.isGranted) {
          debugPrint('✅ 모든 권한이 이미 허용됨');
          return true;
        }
        
        // 권한 요청
        debugPrint('🔄 Android 권한 요청 중...');
        final newCameraStatus = await Permission.camera.request();
        
        PermissionStatus newMediaStatus;
        if (await _isAndroid13OrHigher()) {
          newMediaStatus = await Permission.photos.request();
        } else {
          newMediaStatus = await Permission.storage.request();
        }
        
        debugPrint('🤖 요청 후 권한 상태 - 카메라: $newCameraStatus, 미디어: $newMediaStatus');
        
        return newCameraStatus.isGranted && newMediaStatus.isGranted;
      }
    } catch (e) {
      debugPrint('권한 요청 중 오류: $e');
      return false;
    }
  }

  // Android 13+ (API 33+) 여부 확인
  Future<bool> _isAndroid13OrHigher() async {
    try {
      // Android SDK 버전 확인 (API 33 = Android 13)
      // 실제 구현에서는 더 정확한 방법을 사용할 수 있지만,
      // permission_handler 패키지의 동작을 기반으로 판단
      return true; // Android 13+ 권한 처리 방식 사용
    } catch (e) {
      debugPrint('Android 버전 확인 중 오류: $e');
      return false;
    }
  }

  // 권한 상태 확인
  Future<bool> checkPermissions() async {
    try {
      if (Platform.isIOS) {
        final cameraStatus = await Permission.camera.status;
        final photosStatus = await Permission.photosAddOnly.status;
        
        debugPrint('📱 iOS 권한 확인 - 카메라: $cameraStatus, 사진: $photosStatus');
        
        return cameraStatus.isGranted && (photosStatus.isGranted || photosStatus.isLimited);
      } else {
        final cameraStatus = await Permission.camera.status;
        
        // Android 13+ (API 33+)에서는 READ_MEDIA_IMAGES 권한 사용
        PermissionStatus mediaStatus;
        if (await _isAndroid13OrHigher()) {
          mediaStatus = await Permission.photos.status;
        } else {
          mediaStatus = await Permission.storage.status;
        }
        
        debugPrint('🤖 Android 권한 확인 - 카메라: $cameraStatus, 미디어: $mediaStatus');
        
        return cameraStatus.isGranted && mediaStatus.isGranted;
      }
    } catch (e) {
      debugPrint('권한 확인 중 오류: $e');
      return false;
    }
  }

  // 권한이 영구적으로 거부되었는지 확인
  Future<bool> isPermissionPermanentlyDenied() async {
    try {
      if (Platform.isIOS) {
        final cameraStatus = await Permission.camera.status;
        final photosStatus = await Permission.photosAddOnly.status;
        
        return cameraStatus.isPermanentlyDenied || photosStatus.isPermanentlyDenied;
      } else {
        final cameraStatus = await Permission.camera.status;
        
        // Android 13+ (API 33+)에서는 READ_MEDIA_IMAGES 권한 사용
        PermissionStatus mediaStatus;
        if (await _isAndroid13OrHigher()) {
          mediaStatus = await Permission.photos.status;
        } else {
          mediaStatus = await Permission.storage.status;
        }
        
        return cameraStatus.isPermanentlyDenied || mediaStatus.isPermanentlyDenied;
      }
    } catch (e) {
      debugPrint('권한 상태 확인 중 오류: $e');
      return false;
    }
  }

  // 카메라로 사진 촬영
  Future<File?> takePicture() async {
    try {
      debugPrint('📸 사진 촬영 시작...');

      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.rear,
      );

      if (photo != null) {
        debugPrint('✅ 사진 촬영 성공: ${photo.path}');
        final file = File(photo.path);
        
        // 파일이 실제로 존재하는지 확인
        if (await file.exists()) {
          debugPrint('✅ 파일 존재 확인됨');
          return file;
        } else {
          debugPrint('❌ 파일이 존재하지 않음');
          return null;
        }
      }
      
      debugPrint('❌ 사진 촬영이 취소되거나 실패함');
      return null;
    } catch (e) {
      debugPrint('Error taking picture: $e');
      return null;
    }
  }

  // 갤러리에서 사진 선택
  Future<File?> pickFromGallery() async {
    try {
      debugPrint('🖼️ 갤러리 선택 시작...');

      final XFile? photo = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (photo != null) {
        debugPrint('✅ 갤러리 선택 성공: ${photo.path}');
        final file = File(photo.path);
        
        // 파일이 실제로 존재하는지 확인
        if (await file.exists()) {
          debugPrint('✅ 파일 존재 확인됨');
          return file;
        } else {
          debugPrint('❌ 파일이 존재하지 않음');
          return null;
        }
      }
      
      debugPrint('❌ 갤러리 선택이 취소되거나 실패함');
      return null;
    } catch (e) {
      debugPrint('Error picking from gallery: $e');
      return null;
    }
  }

  // 이미지를 7:5 비율로 자르기 (세로 중심 기준)
  Future<File?> cropImageTo7x5(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) return null;

      final originalWidth = image.width;
      final originalHeight = image.height;

      // 7:5 비율 계산
      final targetRatio = 7 / 5; // 1.4
      final currentRatio = originalWidth / originalHeight;

      int cropWidth, cropHeight;
      int offsetX = 0, offsetY = 0;

      if (currentRatio > targetRatio) {
        // 현재 이미지가 더 넓음 - 좌우를 자름
        cropHeight = originalHeight;
        cropWidth = (originalHeight * targetRatio).round();
        offsetX = (originalWidth - cropWidth) ~/ 2;
      } else {
        // 현재 이미지가 더 높음 - 위아래를 자름 (세로 중심 기준)
        cropWidth = originalWidth;
        cropHeight = (originalWidth / targetRatio).round();
        offsetY = (originalHeight - cropHeight) ~/ 2;
      }

      final croppedImage = img.copyCrop(
        image,
        x: offsetX,
        y: offsetY,
        width: cropWidth,
        height: cropHeight,
      );

      // 임시 파일로 저장
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final croppedFile = File('${tempDir.path}/cropped_$timestamp.jpg');
      
      await croppedFile.writeAsBytes(img.encodeJpg(croppedImage, quality: 95));
      
      return croppedFile;
    } catch (e) {
      debugPrint('Error cropping image: $e');
      return null;
    }
  }

  // 이미지에 터치 마킹 추가
  Future<File?> addTouchMarking(File imageFile, Offset touchPoint, Size imageSize) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) return null;

      // 터치 포인트를 이미지 좌표로 변환
      final scaleX = image.width / imageSize.width;
      final scaleY = image.height / imageSize.height;
      final markX = (touchPoint.dx * scaleX).round();
      final markY = (touchPoint.dy * scaleY).round();

      // 원 그리기 (반지름 30픽셀, 빨간색) - 간단한 구현
      final radius = 30;
      final red = img.ColorRgb8(255, 0, 0);

      // 간단한 원 그리기 (픽셀 단위로)
      for (int x = markX - radius; x <= markX + radius; x++) {
        for (int y = markY - radius; y <= markY + radius; y++) {
          final distance = sqrt(pow(x - markX, 2) + pow(y - markY, 2));
          if (distance <= radius && 
              x >= 0 && x < image.width && 
              y >= 0 && y < image.height) {
            if (distance >= radius - 3) { // 테두리만
              image.setPixel(x, y, red);
            }
          }
        }
      }

      // 저장
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final markedFile = File('${tempDir.path}/marked_$timestamp.jpg');
      
      await markedFile.writeAsBytes(img.encodeJpg(image));
      
      return markedFile;
    } catch (e) {
      debugPrint('Error adding touch marking: $e');
      return null;
    }
  }

  // 사진을 앱 디렉토리에 영구 저장 및 갤러리에 저장
  Future<String?> savePhotoToAppDirectory(
    File photoFile,
    int defectOrder,
    String space,
    String location,
    String content,
    String photoType, // "근경" 또는 "원경"
    String complexName,
    String dong,
    String ho, {
    bool saveToGallery = true, // 갤러리 저장 옵션
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory('${appDir.path}/photos');
      
      if (!await photosDir.exists()) {
        await photosDir.create(recursive: true);
      }

      // 파일명 생성
      final now = DateTime.now();
      final dateStr = DateFormat('yyyy-MM-dd').format(now);
      final cleanContent = content.replaceAll(RegExp(r'[^\w가-힣]'), '');
      final fileName = '${defectOrder}_${space}_${location}_${cleanContent}_${photoType}_${complexName}_$dong동_$ho호_$dateStr.png';
      
      // 1. 앱 디렉토리에 저장
      final savedFile = File('${photosDir.path}/$fileName');
      await photoFile.copy(savedFile.path);
      
      // 1.5. 백업 디렉토리에도 복사 (복원용)
      final backupPath = await _createBackupCopy(savedFile, fileName);
      
      // 2. 갤러리에 저장 (옵션)
      String? galleryPath;
      if (saveToGallery) {
        try {
          if (await Gal.hasAccess()) {
            await Gal.putImage(savedFile.path, album: 'NOWAPP');
            debugPrint('🖼️ 갤러리 저장 완료 (GAL)');
          } else {
            await Gal.requestAccess();
            if (await Gal.hasAccess()) {
              await Gal.putImage(savedFile.path, album: 'NOWAPP');
              debugPrint('🖼️ 갤러리 저장 완료 (GAL, 권한 요청 후)');
            } else {
              debugPrint('⚠️ 갤러리 접근 권한 없음');
            }
          }
          // gal은 경로를 반환하지 않음 → 해시/파일명 기반 매칭 사용
        } catch (e) {
          debugPrint('⚠️ 갤러리 저장 실패: $e');
        }
      }

      // 3. 메타데이터 저장 및 갤러리 인덱스 업데이트
      try {
        final metadata = await PhotoMetadata.fromFile(
          savedFile.path,
          saveToGallery ? 'camera' : 'gallery',
          galleryPath: galleryPath,
          backupPath: backupPath,
        );
        await PhotoMetadataService.instance.savePhotoMetadata(metadata);
        if (galleryPath != null && galleryPath.isNotEmpty) {
          await PhotoMetadataService.instance.addToGalleryIndex(
            galleryPath,
            metadata.fileHash,
          );
        }
        debugPrint('💾 메타데이터 저장 완료: $fileName');
      } catch (e) {
        debugPrint('⚠️ 메타데이터 저장 실패: $e');
      }
      
      return savedFile.path;
    } catch (e) {
      debugPrint('Error saving photo: $e');
      return null;
    }
  }

  // 저장된 사진 경로 검증
  Future<bool> isPhotoExists(String photoPath) async {
    try {
      final file = File(photoPath);
      return await file.exists();
    } catch (e) {
      debugPrint('Error checking photo: $e');
      return false;
    }
  }

  // 사진 삭제
  Future<bool> deletePhoto(String photoPath) async {
    try {
      final file = File(photoPath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error deleting photo: $e');
      return false;
    }
  }

  // 갤러리에서 파일명으로 사진 찾기 및 복원
  Future<String?> restorePhotoFromGallery(String originalFileName) async {
    try {
      debugPrint('🔍 갤러리에서 사진 복원 시도: $originalFileName');
      
      // 갤러리에서 사진 선택
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 95,
      );
      
      if (pickedFile == null) {
        debugPrint('❌ 사용자가 사진 선택을 취소함');
        return null;
      }
      
      debugPrint('✅ 갤러리에서 사진 선택됨: ${pickedFile.path}');
      
      // 선택된 사진을 앱 디렉토리로 복사
      final directory = await getApplicationDocumentsDirectory();
      final appPhotoDir = Directory('${directory.path}/photos');
      
      if (!await appPhotoDir.exists()) {
        await appPhotoDir.create(recursive: true);
      }
      
      // 원본 파일명 유지하면서 복사
      final restoredPath = '${appPhotoDir.path}/$originalFileName';
      
      // 파일 복사
      await File(pickedFile.path).copy(restoredPath);
      
      debugPrint('✅ 사진 복원 완료: $restoredPath');
      return restoredPath;
      
    } catch (e) {
      debugPrint('💥 갤러리에서 사진 복원 중 오류: $e');
      return null;
    }
  }

  // 백업 복사본 생성
  Future<String?> _createBackupCopy(File originalFile, String fileName) async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final backupDir = Directory('${directory.path}/backup_photos');
      
      if (!await backupDir.exists()) {
        await backupDir.create(recursive: true);
      }
      
      final backupFile = File('${backupDir.path}/$fileName');
      await originalFile.copy(backupFile.path);
      
      debugPrint('📦 백업 복사본 생성: $fileName');
      return backupFile.path;
    } catch (e) {
      debugPrint('⚠️ 백업 생성 실패 (원본은 정상 저장됨): $e');
      return null;
    }
  }

  // 간단한 자동 사진 복원 (하자 데이터 경로 기반)
  Future<bool> autoRestorePhoto(String photoPath) async {
    try {
      final file = File(photoPath);
      
      // 파일이 이미 존재하면 복원 불필요
      if (await file.exists()) {
        return true;
      }
      
      final fileName = photoPath.split('/').last;
      debugPrint('🔍 자동 복원 시도: $fileName');
      
      // 갤러리의 최근 사진들에서 동일한 이름 패턴 찾기
      // (실제로는 파일명 패턴 매칭으로 찾을 수 있음)
      
      // 임시 방법: 백업 디렉토리에서 찾기
      final directory = await getApplicationDocumentsDirectory();
      final backupDir = Directory('${directory.path}/backup_photos');
      
      if (await backupDir.exists()) {
        final backupFile = File('${backupDir.path}/$fileName');
        if (await backupFile.exists()) {
          // 백업에서 복원
          final targetDir = Directory(photoPath).parent;
          if (!await targetDir.exists()) {
            await targetDir.create(recursive: true);
          }
          
          await backupFile.copy(photoPath);
          debugPrint('✅ 백업에서 자동 복원 성공: $fileName');
          return true;
        }
      }
      
      debugPrint('❌ 자동 복원 실패: $fileName (백업 없음)');
      return false;
      
    } catch (e) {
      debugPrint('💥 자동 복원 오류: $e');
      return false;
    }
  }

  // 모든 사진 파일 백업 상태 확인
  Future<Map<String, bool>> checkAllPhotosBackupStatus(List<String> photoPaths) async {
    Map<String, bool> backupStatus = {};
    
    for (final photoPath in photoPaths) {
      try {
        final file = File(photoPath);
        final exists = await file.exists();
        final fileName = photoPath.split('/').last;
        
        backupStatus[fileName] = exists;
        
        if (!exists) {
          debugPrint('❌ 누락된 사진: $fileName ($photoPath)');
        } else {
          debugPrint('✅ 존재하는 사진: $fileName');
        }
      } catch (e) {
        final fileName = photoPath.split('/').last;
        backupStatus[fileName] = false;
        debugPrint('💥 사진 상태 확인 오류: $fileName - $e');
      }
    }
    
    return backupStatus;
  }

  // 사진 파일 무결성 검사
  Future<bool> verifyPhotoIntegrity(String photoPath) async {
    try {
      final file = File(photoPath);
      
      if (!await file.exists()) {
        debugPrint('❌ 파일이 존재하지 않음: $photoPath');
        return false;
      }
      
      final fileSize = await file.length();
      if (fileSize == 0) {
        debugPrint('⚠️ 파일이 비어있음: $photoPath');
        return false;
      }
      
      // 이미지 파일 형식 검증
      final bytes = await file.readAsBytes();
      if (bytes.length < 10) {
        debugPrint('⚠️ 파일이 너무 작음: $photoPath');
        return false;
      }
      
      // 기본적인 이미지 헤더 확인
      final header = bytes.take(10).toList();
      
      // JPEG 시그니처 확인 (FF D8)
      if (header[0] == 0xFF && header[1] == 0xD8) {
        debugPrint('✅ JPEG 파일 확인: $photoPath');
        return true;
      }
      
      // PNG 시그니처 확인 (89 50 4E 47)
      if (header[0] == 0x89 && header[1] == 0x50 && 
          header[2] == 0x4E && header[3] == 0x47) {
        debugPrint('✅ PNG 파일 확인: $photoPath');
        return true;
      }
      
      debugPrint('⚠️ 알 수 없는 이미지 형식: $photoPath');
      return false;
      
    } catch (e) {
      debugPrint('💥 사진 무결성 검사 오류: $e');
      return false;
    }
  }

  // 앱 시작 시 사진 디렉토리 스캔 및 정리
  Future<void> scanAndCleanupPhotos() async {
    try {
      debugPrint('🔍 사진 디렉토리 스캔 시작');
      
      final directory = await getApplicationDocumentsDirectory();
      final photoDir = Directory('${directory.path}/photos');
      
      if (!await photoDir.exists()) {
        debugPrint('📁 사진 디렉토리가 존재하지 않음, 생성함');
        await photoDir.create(recursive: true);
        return;
      }
      
      final files = await photoDir.list().toList();
      debugPrint('📊 총 ${files.length}개 파일 발견');
      
      int validPhotos = 0;
      int invalidPhotos = 0;
      
      for (final entity in files) {
        if (entity is File) {
          final isValid = await verifyPhotoIntegrity(entity.path);
          if (isValid) {
            validPhotos++;
          } else {
            invalidPhotos++;
            debugPrint('🗑️ 유효하지 않은 파일 발견: ${entity.path}');
            // 필요시 여기서 손상된 파일 삭제 가능
            // await entity.delete();
          }
        }
      }
      
      debugPrint('📊 스캔 완료 - 유효: $validPhotos개, 무효: $invalidPhotos개');
      
    } catch (e) {
      debugPrint('💥 사진 디렉토리 스캔 중 오류: $e');
    }
  }
} 