import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class ImageOptimizationService {
  static ImageOptimizationService? _instance;
  static ImageOptimizationService get instance => 
      _instance ??= ImageOptimizationService._();
  
  ImageOptimizationService._();

  // 캐시된 이미지들을 저장
  final Map<String, Uint8List> _imageCache = {};
  final Map<String, img.Image> _processedImageCache = {};
  
  // 최대 캐시 크기 (MB)
  static const int maxCacheSizeMB = 100;
  static const int maxCacheSizeBytes = maxCacheSizeMB * 1024 * 1024;
  
  // PDF용 이미지 최적화 설정
  static const int pdfImageMaxWidth = 800;
  static const int pdfImageMaxHeight = 600;
  static const int pdfImageQuality = 85;

  // 이미지 캐시 정리
  void clearCache() {
    _imageCache.clear();
    _processedImageCache.clear();
    debugPrint('🧹 이미지 캐시 정리 완료');
  }

  // 캐시 크기 확인 및 관리
  void _manageCacheSize() {
    int totalSize = 0;
    _imageCache.forEach((key, value) {
      totalSize += value.length;
    });

    if (totalSize > maxCacheSizeBytes) {
      debugPrint('⚠️ 캐시 크기 초과 (${(totalSize / 1024 / 1024).toStringAsFixed(1)}MB), 정리 시작');
      
      // 가장 오래된 항목부터 제거 (간단한 구현)
      final keysToRemove = _imageCache.keys.take(_imageCache.length ~/ 2).toList();
      for (final key in keysToRemove) {
        _imageCache.remove(key);
        _processedImageCache.remove(key);
      }
      
      debugPrint('✅ 캐시 정리 완료: ${keysToRemove.length}개 항목 제거');
    }
  }

  // 이미지 파일 존재 및 유효성 빠른 검증
  Future<bool> isValidImageFile(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) return false;
      
      final size = await file.length();
      if (size < 100 || size > 50 * 1024 * 1024) return false; // 100B ~ 50MB
      
      // 헤더만 읽어서 빠른 포맷 검증
      final randomAccessFile = await file.open();
      final header = await randomAccessFile.read(8);
      await randomAccessFile.close();
      
      // PNG: 89 50 4E 47
      if (header.length >= 4 && 
          header[0] == 0x89 && header[1] == 0x50 && 
          header[2] == 0x4E && header[3] == 0x47) {
        return true;
      }
      
      // JPEG: FF D8
      if (header.length >= 2 && header[0] == 0xFF && header[1] == 0xD8) {
        return true;
      }
      
      return false;
    } catch (e) {
      return false;
    }
  }

  // 이미지 최적화 (크기 조정 + 압축)
  Future<Uint8List?> optimizeImageForPDF(String imagePath, {bool cacheResult = true}) async {
    try {
      // 캐시 확인 (대량 처리 시 비활성화 가능)
      final cacheKey = '${imagePath}_pdf_optimized';
      if (cacheResult && _imageCache.containsKey(cacheKey)) {
        debugPrint('📋 캐시에서 최적화된 이미지 로드: $imagePath');
        return _imageCache[cacheKey];
      }

      debugPrint('🔄 이미지 최적화 시작: $imagePath');
      final stopwatch = Stopwatch()..start();

      // 파일 유효성 검증
      if (!await isValidImageFile(imagePath)) {
        debugPrint('❌ 유효하지 않은 이미지 파일: $imagePath');
        return null;
      }

      // 이미지 파일 읽기
      final file = File(imagePath);
      final originalBytes = await file.readAsBytes();
      final originalSizeMB = (originalBytes.length / 1024 / 1024);
      
      debugPrint('📊 원본 이미지 크기: ${originalSizeMB.toStringAsFixed(2)}MB');

      // 이미지 디코딩
      img.Image? image;
      
             // 처리된 이미지 캐시 확인
       if (_processedImageCache.containsKey(imagePath)) {
         image = _processedImageCache[imagePath]!;
         debugPrint('📋 캐시에서 처리된 이미지 로드');
       } else {
         final decodedImage = img.decodeImage(originalBytes);
         if (decodedImage == null) {
           debugPrint('❌ 이미지 디코딩 실패: $imagePath');
           return null;
         }
         image = decodedImage;
         _processedImageCache[imagePath] = image;
       }

       debugPrint('📐 원본 크기: ${image.width}x${image.height}');

       // 크기 조정이 필요한지 확인
       img.Image optimizedImage = image;
      
      if (image.width > pdfImageMaxWidth || image.height > pdfImageMaxHeight) {
        // 비율 유지하면서 크기 조정
        final aspectRatio = image.width / image.height;
        int newWidth, newHeight;
        
        if (aspectRatio > 1) {
          // 가로가 더 긴 경우
          newWidth = pdfImageMaxWidth;
          newHeight = (pdfImageMaxWidth / aspectRatio).round();
        } else {
          // 세로가 더 긴 경우
          newHeight = pdfImageMaxHeight;
          newWidth = (pdfImageMaxHeight * aspectRatio).round();
        }
        
        debugPrint('🔄 크기 조정: ${image.width}x${image.height} → ${newWidth}x${newHeight}');
        optimizedImage = img.copyResize(
          image,
          width: newWidth,
          height: newHeight,
          interpolation: img.Interpolation.linear,
        );
      }

      // JPEG로 압축 (품질 설정)
      final optimizedBytes = Uint8List.fromList(
        img.encodeJpg(optimizedImage, quality: pdfImageQuality),
      );
      
      final optimizedSizeMB = (optimizedBytes.length / 1024 / 1024);
      final compressionRatio = ((originalBytes.length - optimizedBytes.length) / originalBytes.length * 100);
      
      stopwatch.stop();
      debugPrint('✅ 이미지 최적화 완료:');
      debugPrint('  - 처리 시간: ${stopwatch.elapsedMilliseconds}ms');
      debugPrint('  - 크기: ${originalSizeMB.toStringAsFixed(2)}MB → ${optimizedSizeMB.toStringAsFixed(2)}MB');
      debugPrint('  - 압축률: ${compressionRatio.toStringAsFixed(1)}%');

      // 캐시에 저장 (옵션)
      if (cacheResult) {
        _imageCache[cacheKey] = optimizedBytes;
        _manageCacheSize();
      }

      return optimizedBytes;
      
    } catch (e) {
      debugPrint('❌ 이미지 최적화 실패: $imagePath - $e');
      return null;
    }
  }

  // 여러 이미지를 (제한된 동시성으로) 최적화
  Future<Map<String, Uint8List>> optimizeImagesInParallel(
    List<String> imagePaths, {
    int maxConcurrent = 2,
    bool cacheResults = true,
  }) async {
    debugPrint('🚀 이미지 최적화 시작: ${imagePaths.length}개 (동시 처리: $maxConcurrent)');
    final stopwatch = Stopwatch()..start();

    final results = <String, Uint8List>{};

    // 빈 입력 처리
    if (imagePaths.isEmpty) {
      return results;
    }

    // 배치로 처리하여 메모리 피크를 낮춤
    for (int i = 0; i < imagePaths.length; i += maxConcurrent) {
      final chunk = imagePaths.sublist(
        i,
        (i + maxConcurrent).clamp(0, imagePaths.length),
      );

      final futures = chunk.map((path) async {
        final optimized = await optimizeImageForPDF(path, cacheResult: cacheResults);
        return MapEntry(path, optimized);
      }).toList();

      final completed = await Future.wait(futures);
      for (final entry in completed) {
        if (entry.value != null) {
          results[entry.key] = entry.value!;
        }
      }

      // 배치 간 잠시 양보하여 GC 기회 제공
      await Future.delayed(const Duration(milliseconds: 10));

      // 내부 캐시 사이즈 관리 (캐시 사용 시)
      if (cacheResults) {
        _manageCacheSize();
      }
    }

    stopwatch.stop();
    debugPrint('✅ 이미지 최적화 완료:');
    debugPrint('  - 총 처리 시간: ${stopwatch.elapsedMilliseconds}ms');
    debugPrint('  - 성공: ${results.length}/${imagePaths.length}개');

    return results;
  }

  // 썸네일 생성 (리스트 화면용)
  Future<Uint8List?> generateThumbnail(String imagePath, {int size = 150}) async {
    try {
      final cacheKey = '${imagePath}_thumb_$size';
      if (_imageCache.containsKey(cacheKey)) {
        return _imageCache[cacheKey];
      }

      if (!await isValidImageFile(imagePath)) return null;

      final file = File(imagePath);
      final originalBytes = await file.readAsBytes();
      
      final image = img.decodeImage(originalBytes);
      if (image == null) return null;

      // 정사각형 썸네일로 크기 조정
      final thumbnail = img.copyResizeCropSquare(image, size: size);
      final thumbnailBytes = Uint8List.fromList(
        img.encodeJpg(thumbnail, quality: 75),
      );

      _imageCache[cacheKey] = thumbnailBytes;
      return thumbnailBytes;
      
    } catch (e) {
      debugPrint('❌ 썸네일 생성 실패: $imagePath - $e');
      return null;
    }
  }

  // 이미지 정보 빠른 조회
  Future<Map<String, dynamic>?> getImageInfo(String imagePath) async {
    try {
      if (!await isValidImageFile(imagePath)) return null;

      final file = File(imagePath);
      final bytes = await file.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) return null;

      return {
        'width': image.width,
        'height': image.height,
        'fileSize': bytes.length,
        'aspectRatio': image.width / image.height,
        'needsOptimization': image.width > pdfImageMaxWidth || image.height > pdfImageMaxHeight,
      };
    } catch (e) {
      return null;
    }
  }

  // 최적화 필요 여부 빠른 판단
  Future<bool> needsOptimization(String imagePath) async {
    try {
      final info = await getImageInfo(imagePath);
      if (info == null) return false;
      
      return info['needsOptimization'] as bool;
    } catch (e) {
      return false;
    }
  }

  // 메모리 사용량 보고
  Map<String, dynamic> getMemoryUsage() {
    int cacheSize = 0;
    _imageCache.forEach((key, value) {
      cacheSize += value.length;
    });

    return {
      'cachedImages': _imageCache.length,
      'processedImages': _processedImageCache.length,
      'cacheSizeMB': (cacheSize / 1024 / 1024).toStringAsFixed(2),
      'maxCacheSizeMB': maxCacheSizeMB,
    };
  }

  // 성능 통계 출력
  void printPerformanceStats() {
    final usage = getMemoryUsage();
    debugPrint('📊 이미지 최적화 서비스 상태:');
    debugPrint('  - 캐시된 이미지: ${usage['cachedImages']}개');
    debugPrint('  - 처리된 이미지: ${usage['processedImages']}개');
    debugPrint('  - 캐시 크기: ${usage['cacheSizeMB']}MB / ${usage['maxCacheSizeMB']}MB');
  }
} 