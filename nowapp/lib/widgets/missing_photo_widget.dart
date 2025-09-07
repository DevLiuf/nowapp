import 'package:flutter/material.dart';
import 'dart:io';
import '../services/auto_photo_restoration_service.dart';

class MissingPhotoWidget extends StatefulWidget {
  final String photoPath;
  final Function(String?) onPhotoRestored;
  final double? width;
  final double? height;

  const MissingPhotoWidget({
    super.key,
    required this.photoPath,
    required this.onPhotoRestored,
    this.width,
    this.height,
  });

  @override
  State<MissingPhotoWidget> createState() => _MissingPhotoWidgetState();
}

class _MissingPhotoWidgetState extends State<MissingPhotoWidget> {
  bool _isRestoring = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width ?? 150,
      height: widget.height ?? 150,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border.all(
          color: Colors.orange,
          width: 2,
          style: BorderStyle.solid,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: _isRestoring
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    color: Colors.orange,
                    strokeWidth: 2,
                  ),
                  SizedBox(height: 8),
                  Text(
                    '복원 중...',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.orange,
                    ),
                  ),
                ],
              ),
            )
          : Stack(
              children: [
                // 배경 아이콘
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        size: 48,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '사진 누락',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _getFileName(),
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[500],
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                // 복원 버튼
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: IconButton(
                      onPressed: _restorePhoto,
                      icon: const Icon(
                        Icons.restore,
                        color: Colors.white,
                        size: 16,
                      ),
                      iconSize: 16,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      tooltip: '사진 복원',
                    ),
                  ),
                ),
                // 경고 배지
                Positioned(
                  top: 4,
                  left: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.warning,
                          color: Colors.white,
                          size: 12,
                        ),
                        SizedBox(width: 2),
                        Text(
                          '누락',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  String _getFileName() {
    if (widget.photoPath.isEmpty) return '';
    final fileName = widget.photoPath.split('/').last;
    if (fileName.length > 20) {
      return '${fileName.substring(0, 17)}...';
    }
    return fileName;
  }

  Future<void> _restorePhoto() async {
    if (_isRestoring) return;

    setState(() {
      _isRestoring = true;
    });

    try {
      // 자동 복원 시도
      final restoredPath = await AutoPhotoRestorationService.instance
          .restoreSpecificPhoto(widget.photoPath);

      if (restoredPath != null) {
        // 자동 복원 성공
        _showSuccessSnackBar('사진이 자동으로 복원되었습니다!');
        widget.onPhotoRestored(restoredPath);
      } else {
        // 자동 복원 실패 - 수동 선택 요청
        if (mounted) {
          await AutoPhotoRestorationService.instance.requestManualRestoration(
            context,
            widget.photoPath,
            (restoredPath) {
              if (restoredPath != null) {
                _showSuccessSnackBar('사진이 수동으로 복원되었습니다!');
                widget.onPhotoRestored(restoredPath);
              } else {
                _showErrorSnackBar('사진 복원을 취소했습니다');
              }
            },
          );
        }
      }
    } catch (e) {
      _showErrorSnackBar('사진 복원 중 오류가 발생했습니다');
      debugPrint('❌ 사진 복원 오류: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isRestoring = false;
        });
      }
    }
  }

  void _showSuccessSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white),
              const SizedBox(width: 8),
              Text(message),
            ],
          ),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showErrorSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error, color: Colors.white),
              const SizedBox(width: 8),
              Text(message),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}

class SmartPhotoWidget extends StatelessWidget {
  final String? photoPath;
  final Function(String?)? onPhotoRestored;
  final double? width;
  final double? height;
  final VoidCallback? onTap;

  const SmartPhotoWidget({
    super.key,
    required this.photoPath,
    this.onPhotoRestored,
    this.width,
    this.height,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (photoPath == null || photoPath!.isEmpty) {
      return Container(
        width: width ?? 150,
        height: height ?? 150,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Icon(
            Icons.photo_outlined,
            size: 48,
            color: Colors.grey[400],
          ),
        ),
      );
    }

    final file = File(photoPath!);

    return FutureBuilder<bool>(
      future: file.exists(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // 로딩 중
          return Container(
            width: width ?? 150,
            height: height ?? 150,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        final exists = snapshot.data ?? false;

        if (exists) {
          // 사진이 존재함
          return GestureDetector(
            onTap: onTap,
            child: Container(
              width: width ?? 150,
              height: height ?? 150,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  file,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    // 파일 존재하지만 이미지 로드 실패
                    return _buildErrorWidget();
                  },
                ),
              ),
            ),
          );
        } else {
          // 사진이 누락됨
          if (onPhotoRestored != null) {
            return MissingPhotoWidget(
              photoPath: photoPath!,
              onPhotoRestored: onPhotoRestored!,
              width: width,
              height: height,
            );
          } else {
            return _buildErrorWidget();
          }
        }
      },
    );
  }

  Widget _buildErrorWidget() {
    return Container(
      width: width ?? 150,
      height: height ?? 150,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border.all(color: Colors.red, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.red[400],
            ),
            const SizedBox(height: 8),
            Text(
              '사진 오류',
              style: TextStyle(
                fontSize: 12,
                color: Colors.red[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
} 