import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

class PhotoPreviewScreen extends StatefulWidget {
  final String imagePath;
  final bool isCloseUp;

  const PhotoPreviewScreen({
    super.key,
    required this.imagePath,
    required this.isCloseUp,
  });

  @override
  State<PhotoPreviewScreen> createState() => _PhotoPreviewScreenState();
}

class _PhotoPreviewScreenState extends State<PhotoPreviewScreen> {
  File? _croppedImage;
  List<CircleMarker> _markers = [];
  bool _isProcessing = false;
  GlobalKey _imageKey = GlobalKey();
  
  // 드래그 관련 변수들
  CircleMarker? _currentDragMarker;
  Offset? _dragStartPosition;

  @override
  void initState() {
    super.initState();
    debugPrint('🎬 PhotoPreviewScreen 초기화: ${widget.imagePath}');
    debugPrint('📝 초기 마킹 개수: ${_markers.length}개');
    _cropImageTo7x5();
  }

  Future<void> _cropImageTo7x5() async {
    setState(() {
      _isProcessing = true;
    });

    try {
      final originalFile = File(widget.imagePath);
      final bytes = await originalFile.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) {
        throw Exception('이미지를 불러올 수 없습니다.');
      }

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
      final croppedFile = File('${tempDir.path}/preview_$timestamp.jpg');
      
      await croppedFile.writeAsBytes(img.encodeJpg(croppedImage, quality: 95));
      
      if (mounted) {
        setState(() {
          _croppedImage = croppedFile;
          _isProcessing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('이미지 처리 실패: $e')),
        );
      }
    }
  }

  void _startDragMarker(Offset localPosition) {
    final RenderBox? renderBox = _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final size = renderBox.size;
      debugPrint('🎯 드래그 시작: 위치 (${localPosition.dx}, ${localPosition.dy})');
      setState(() {
        _dragStartPosition = localPosition;
        _currentDragMarker = CircleMarker(
          position: localPosition,
          imageSize: size,
          radius: 10.0, // 최소 반지름
        );
      });
    }
  }

  void _updateDragMarker(Offset currentPosition) {
    if (_dragStartPosition != null && _currentDragMarker != null) {
      final distance = (_dragStartPosition! - currentPosition).distance;
      final radius = math.max(10.0, distance); // 최소 반지름 10
      
      setState(() {
        _currentDragMarker = CircleMarker(
          position: _dragStartPosition!,
          imageSize: _currentDragMarker!.imageSize,
          radius: radius,
        );
      });
    }
  }

  void _finishDragMarker() {
    if (_currentDragMarker != null) {
      debugPrint('✅ 마킹 완료: 위치 (${_currentDragMarker!.position.dx}, ${_currentDragMarker!.position.dy}), 반지름: ${_currentDragMarker!.radius}');
      setState(() {
        _markers.add(_currentDragMarker!);
        debugPrint('📝 현재 마킹 개수: ${_markers.length}개');
        _currentDragMarker = null;
        _dragStartPosition = null;
      });
    } else {
      debugPrint('⚠️ 드래그 마킹이 null입니다');
    }
  }

  Future<File?> _applyMarkersToImage({Size? preGetContainerSize}) async {
    debugPrint('🚀 _applyMarkersToImage 시작');
    debugPrint('📋 현재 마킹 상태: ${_markers.length}개');
    
    if (_croppedImage == null) {
      debugPrint('❌ _croppedImage가 null입니다');
      return null;
    }

    try {
      final bytes = await _croppedImage!.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) {
        debugPrint('❌ 이미지 디코딩 실패');
        return _croppedImage;
      }

      debugPrint('📊 이미지 정보: ${image.width}x${image.height}');

      // 마킹이 있는 경우에만 마킹을 적용
      if (_markers.isNotEmpty) {
        Size? containerSize = preGetContainerSize;
        
        // 미리 가져온 크기가 없으면 다시 시도
        if (containerSize == null) {
          debugPrint('🔍 renderBox 찾기 시도...');
          final RenderBox? renderBox = _imageKey.currentContext?.findRenderObject() as RenderBox?;
          debugPrint('📦 renderBox 결과: ${renderBox != null ? "찾음" : "null"}');
          
          if (renderBox != null) {
            containerSize = renderBox.size;
          }
        }
        
        if (containerSize != null) {
          // AspectRatio(7/5)가 적용된 실제 표시 크기는 renderBox.size와 동일
          // 7:5로 크롭된 이미지가 7:5 AspectRatio 컨테이너에 BoxFit.contain으로 표시되므로
          // 이미지가 컨테이너를 완전히 채움
          final displayWidth = containerSize.width;
          final displayHeight = containerSize.height;
          
          final scaleX = image.width / displayWidth;
          final scaleY = image.height / displayHeight;

          debugPrint('🎯 마킹 적용 시작: ${_markers.length}개 마커');
          debugPrint('📐 표시 크기: ${displayWidth}x${displayHeight}');
          debugPrint('📐 이미지 크기: ${image.width}x${image.height}');
          debugPrint('📐 스케일: $scaleX x $scaleY');
          
          // 각 마커에 대해 원 그리기
          for (final marker in _markers) {
            final markX = (marker.position.dx * scaleX).round();
            final markY = (marker.position.dy * scaleY).round();
            final radius = math.max(3, (marker.radius * scaleX).round()); // 최소 3px

            debugPrint('🔴 화면 좌표: (${marker.position.dx}, ${marker.position.dy}), 반지름: ${marker.radius}');
            debugPrint('🔴 이미지 좌표: ($markX, $markY), 반지름: $radius');
            
            // 이미지 범위 내에서만 그리기
            if (markX >= 0 && markY >= 0 && markX < image.width && markY < image.height) {
              _drawCircleOnImage(image, markX, markY, radius);
            } else {
              debugPrint('⚠️ 좌표가 이미지 범위를 벗어남: ($markX, $markY)');
            }
          }
        } else {
          debugPrint('❌ containerSize를 얻을 수 없어서 마킹을 적용할 수 없습니다');
        }
      } else {
        debugPrint('⚠️ 마킹이 없습니다. 원본 이미지 그대로 저장합니다.');
      }

      // 최종 이미지 저장 (마킹 여부와 관계없이)
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final finalFile = File('${tempDir.path}/final_${_markers.isNotEmpty ? 'marked' : 'clean'}_$timestamp.png');
      
      await finalFile.writeAsBytes(img.encodePng(image));
      
      debugPrint('📸 최종 이미지 저장 완료: ${finalFile.path}');
      return finalFile;
    } catch (e) {
      debugPrint('마킹 적용 중 오류: $e');
      return _croppedImage;
    }
  }

  void _drawCircleOnImage(img.Image image, int centerX, int centerY, int radius) {
    debugPrint('🎨 원 그리기 시작: 중심($centerX, $centerY), 반지름: $radius');
    final red = img.ColorRgb8(255, 0, 0);
    final thickness = 3;
    int pixelsDrawn = 0;

    // 원 테두리 그리기
    for (int x = centerX - radius - thickness; x <= centerX + radius + thickness; x++) {
      for (int y = centerY - radius - thickness; y <= centerY + radius + thickness; y++) {
        if (x >= 0 && x < image.width && y >= 0 && y < image.height) {
          final distance = math.sqrt(math.pow(x - centerX, 2) + math.pow(y - centerY, 2));
          if (distance >= radius - thickness && distance <= radius + thickness) {
            image.setPixel(x, y, red);
            pixelsDrawn++;
          }
        }
      }
    }
    debugPrint('🎨 원 그리기 완료: ${pixelsDrawn}개 픽셀 변경됨');
  }

  void _undoLastMarking() {
    if (_markers.isNotEmpty) {
      setState(() {
        _markers.removeLast();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          widget.isCloseUp ? '근경 사진 확인' : '원경 사진 확인',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        automaticallyImplyLeading: false, // 뒤로가기 버튼 제거
        actions: [
          // Undo 버튼
          if (_markers.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.undo, color: Colors.white),
              onPressed: _undoLastMarking,
              tooltip: '마지막 마킹 취소',
            ),
        ],
      ),
      body: _isProcessing
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text(
                    '이미지 처리 중...',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // 상단 안내 텍스트
                Container(
                  padding: const EdgeInsets.all(16),
                  child: const Text(
                    '하자 부분을 터치하고 드래그하여 원의 크기를 조절하세요\n드래그 거리가 원의 반지름이 됩니다',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                
                // 이미지 영역
                Expanded(
                  child: Center(
                    child: _croppedImage != null
                        ? GestureDetector(
                            onPanStart: (details) {
                              final RenderBox? renderBox = _imageKey.currentContext?.findRenderObject() as RenderBox?;
                              if (renderBox != null) {
                                final localPosition = renderBox.globalToLocal(details.globalPosition);
                                _startDragMarker(localPosition);
                              }
                            },
                            onPanUpdate: (details) {
                              final RenderBox? renderBox = _imageKey.currentContext?.findRenderObject() as RenderBox?;
                              if (renderBox != null && _dragStartPosition != null) {
                                final localPosition = renderBox.globalToLocal(details.globalPosition);
                                _updateDragMarker(localPosition);
                              }
                            },
                            onPanEnd: (details) {
                              _finishDragMarker();
                            },
                            child: Stack(
                              children: [
                                Container(
                                  key: _imageKey,
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context).size.width * 0.9,
                                    maxHeight: MediaQuery.of(context).size.height * 0.6,
                                  ),
                                  child: AspectRatio(
                                    aspectRatio: 7 / 5,
                                    child: Image.file(
                                      _croppedImage!,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                
                                // 마커 오버레이
                                if (_markers.isNotEmpty || _currentDragMarker != null)
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: CircleMarkerPainter(_markers, _currentDragMarker),
                                    ),
                                  ),
                              ],
                            ),
                          )
                        : const CircularProgressIndicator(color: Colors.white),
                  ),
                ),
                
                // 하단 버튼들
                Container(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      // 다시찍기
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('다시찍기'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                      
                      const SizedBox(width: 16),
                      
                      // 완료
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            debugPrint('🔵 완료 버튼 클릭 - 마킹 개수: ${_markers.length}개');
                            
                            // _isProcessing을 설정하기 전에 renderBox 정보를 미리 가져오기
                            RenderBox? renderBox;
                            Size? containerSize;
                            if (_markers.isNotEmpty) {
                              renderBox = _imageKey.currentContext?.findRenderObject() as RenderBox?;
                              if (renderBox != null) {
                                containerSize = renderBox.size;
                                debugPrint('📐 미리 가져온 컨테이너 크기: ${containerSize.width}x${containerSize.height}');
                              } else {
                                debugPrint('❌ renderBox를 미리 가져올 수 없음');
                              }
                            }
                            
                            setState(() {
                              _isProcessing = true;
                            });
                            
                            try {
                              final finalImage = await _applyMarkersToImage(preGetContainerSize: containerSize);
                              if (mounted) {
                                debugPrint('✅ 완료 - 반환 경로: ${finalImage?.path}');
                                Navigator.pop(context, finalImage?.path);
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _isProcessing = false;
                                });
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('처리 실패: $e')),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.check),
                          label: const Text('완료'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class CircleMarker {
  final Offset position;
  final Size imageSize;
  final double radius;

  CircleMarker({
    required this.position,
    required this.imageSize,
    this.radius = 30.0,
  });
}

class CircleMarkerPainter extends CustomPainter {
  final List<CircleMarker> markers;
  final CircleMarker? currentDragMarker;

  CircleMarkerPainter(this.markers, [this.currentDragMarker]);

  @override
  void paint(Canvas canvas, Size size) {
    // 완성된 마커들 그리기 (빨간색)
    final paint = Paint()
      ..color = Colors.red
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    for (final marker in markers) {
      canvas.drawCircle(marker.position, marker.radius, paint);
    }

    // 현재 드래그 중인 마커 그리기 (반투명 빨간색)
    if (currentDragMarker != null) {
      final dragPaint = Paint()
        ..color = Colors.red.withValues(alpha: 0.7)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;

      canvas.drawCircle(currentDragMarker!.position, currentDragMarker!.radius, dragPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
} 