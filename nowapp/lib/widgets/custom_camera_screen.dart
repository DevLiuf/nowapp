import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'photo_preview_screen.dart';

class CustomCameraScreen extends StatefulWidget {
  final bool isCloseUp;

  const CustomCameraScreen({super.key, required this.isCloseUp});

  @override
  State<CustomCameraScreen> createState() => _CustomCameraScreenState();
}

class _CustomCameraScreenState extends State<CustomCameraScreen> {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isInitialized = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        throw Exception('카메라를 찾을 수 없습니다');
      }

      _cameraController = CameraController(
        _cameras![0],
        ResolutionPreset.ultraHigh, // 4K 화질로 업그레이드 (2160p)
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg, // JPEG 포맷 명시
      );

      await _cameraController!.initialize();
      
      // 추가 화질 설정
      try {
        await _cameraController!.setFlashMode(FlashMode.auto); // 자동 플래시
        debugPrint('📸 카메라 해상도: ${_cameraController!.value.previewSize}');
      } catch (e) {
        debugPrint('카메라 추가 설정 오류: $e');
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('카메라 초기화 오류: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('카메라 초기화 실패: $e')),
        );
      }
    }
  }

  Future<void> _takePicture() async {
    if (!_isInitialized || _cameraController == null || _isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final image = await _cameraController!.takePicture();
      
      if (mounted) {
        // PhotoPreviewScreen으로 이동
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => PhotoPreviewScreen(
              imagePath: image.path,
              isCloseUp: widget.isCloseUp,
            ),
          ),
        );
        
        if (result != null && mounted) {
          Navigator.pop(context, result);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('사진 촬영 실패: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          widget.isCloseUp ? '근경 사진 촬영' : '원경 사진 촬영',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: !_isInitialized
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 16),
                  Text(
                    '카메라 준비 중...',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            )
          : Stack(
              children: [
                // 카메라 프리뷰
                Positioned.fill(
                  child: CameraPreview(_cameraController!),
                ),
                
                // 7:5 가이드박스 오버레이
                Positioned.fill(
                  child: CustomPaint(
                    painter: GuideBoxPainter(),
                  ),
                ),
                
                // 상단 안내 텍스트
                Positioned(
                  top: 20,
                  left: 20,
                  right: 20,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '가이드박스 안에 맞춰 촬영하세요\n(7:5 비율로 자동 크롭됩니다)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                
                // 하단 촬영 버튼
                Positioned(
                  bottom: 40,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: _isLoading ? null : _takePicture,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isLoading ? Colors.grey : Colors.white,
                          border: Border.all(
                            color: Colors.white,
                            width: 4,
                          ),
                        ),
                        child: _isLoading
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(
                                Icons.camera_alt,
                                size: 32,
                                color: Colors.black,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class GuideBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // 7:5 비율 계산
    const aspectRatio = 7 / 5; // 1.4
    
    double guideWidth, guideHeight;
    if (size.width / size.height > aspectRatio) {
      // 화면이 더 넓은 경우, 높이를 기준으로 계산
      guideHeight = size.height * 0.7;
      guideWidth = guideHeight * aspectRatio;
    } else {
      // 화면이 더 높은 경우, 너비를 기준으로 계산
      guideWidth = size.width * 0.9;
      guideHeight = guideWidth / aspectRatio;
    }

    final left = (size.width - guideWidth) / 2;
    final top = (size.height - guideHeight) / 2;
    final right = left + guideWidth;
    final bottom = top + guideHeight;

    // 가이드박스 테두리
    canvas.drawRect(
      Rect.fromLTRB(left, top, right, bottom),
      paint,
    );

    // 모서리 강조선 (각 모서리에 L자 형태)
    final cornerLength = 20.0;
    final cornerPaint = Paint()
      ..color = Colors.yellow
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    // 좌상단
    canvas.drawLine(Offset(left, top), Offset(left + cornerLength, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left, top + cornerLength), cornerPaint);

    // 우상단
    canvas.drawLine(Offset(right, top), Offset(right - cornerLength, top), cornerPaint);
    canvas.drawLine(Offset(right, top), Offset(right, top + cornerLength), cornerPaint);

    // 좌하단
    canvas.drawLine(Offset(left, bottom), Offset(left + cornerLength, bottom), cornerPaint);
    canvas.drawLine(Offset(left, bottom), Offset(left, bottom - cornerLength), cornerPaint);

    // 우하단
    canvas.drawLine(Offset(right, bottom), Offset(right - cornerLength, bottom), cornerPaint);
    canvas.drawLine(Offset(right, bottom), Offset(right, bottom - cornerLength), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
} 