import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import '../models/apartment.dart';
import '../models/defect.dart';
import '../services/camera_service.dart';
import '../services/sync_service.dart';
import '../services/local_storage_service.dart';

import '../widgets/full_screen_image_viewer.dart';
import '../widgets/missing_photo_widget.dart';

import 'defect_form_screen.dart';
import 'equipment_inspection_screen.dart';
import 'report_generation_screen.dart';

class DefectListScreen extends StatefulWidget {
  final Apartment apartment;

  const DefectListScreen({super.key, required this.apartment});

  @override
  State<DefectListScreen> createState() => _DefectListScreenState();
}

class _DefectListScreenState extends State<DefectListScreen> {
  List<Defect> _defects = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDefects();
    _autoCheckAndRestorePhotos();
    _checkTimeAccess();
  }

  // 화면이 다시 표시될 때마다 시간 체크
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkTimeAccess();
  }

  // 시간 접근 권한 체크
  Future<void> _checkTimeAccess() async {
    final hasAccess = await LocalStorageService.instance.checkTimeAccess();
    if (!hasAccess && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('로그인 허용 시간이 만료되었습니다.'),
          backgroundColor: Colors.red,
        ),
      );
      Navigator.of(context).pop(); // 이전 화면으로 돌아가기
    }
  }

  // 간단한 자동 사진 복원 (하자 데이터 경로 기반)
  Future<void> _autoCheckAndRestorePhotos() async {
    try {
      debugPrint('🔍 하자 데이터 경로 기반 사진 복원 시작');

      int restoredCount = 0;

      // 각 하자의 사진 경로를 직접 확인하고 복원
      for (final defect in _defects) {
        // 근경 사진 복원
        if (defect.closeUpPhoto?.isNotEmpty == true) {
          final restored = await CameraService.instance.autoRestorePhoto(
            defect.closeUpPhoto!,
          );
          if (restored) {
            restoredCount++;
            debugPrint('✅ 근경 사진 복원: ${defect.closeUpPhoto}');
          }
        }

        // 원경 사진 복원
        if (defect.widePhoto?.isNotEmpty == true) {
          final restored = await CameraService.instance.autoRestorePhoto(
            defect.widePhoto!,
          );
          if (restored) {
            restoredCount++;
            debugPrint('✅ 원경 사진 복원: ${defect.widePhoto}');
          }
        }
      }

      if (restoredCount > 0) {
        debugPrint('📊 사진 자동 복원 완료: ${restoredCount}개');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$restoredCount개의 사진이 자동으로 복원되었습니다'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
          // 복원된 경우 하자 목록 새로고침
          setState(() {});
        }
      } else {
        debugPrint('✅ 모든 사진이 정상 상태이거나 복원할 백업이 없음');
      }
    } catch (e) {
      debugPrint('💥 자동 사진 복원 오류: $e');
    }
  }

  Future<void> _loadDefects() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // SyncService를 통해 로컬 우선으로 하자 데이터 로드
      debugPrint('📋 하자리스트 화면 데이터 로드 시작 (아파트 ID: ${widget.apartment.id})');
      final defects = await SyncService.instance.getDefects(
        widget.apartment.id,
      );

      debugPrint('📋 하자리스트 화면 로드된 원본 데이터: ${defects.length}개');
      for (int i = 0; i < defects.length; i++) {
        debugPrint(
          '  하자리스트 ${i + 1}: Order=${defects[i].orderIndex}, ID=${defects[i].id}, 내용=${defects[i].content}',
        );
      }

      // orderIndex 순으로 정렬
      defects.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

      debugPrint('📋 하자리스트 화면 정렬 후 데이터: ${defects.length}개');
      for (int i = 0; i < defects.length; i++) {
        debugPrint(
          '  하자리스트 정렬 후 ${i + 1}: Order=${defects[i].orderIndex}, 내용=${defects[i].content}',
        );
      }

      setState(() {
        _defects = defects;
      });
    } catch (e) {
      debugPrint('Error loading defects: $e');
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _deleteDefect(Defect defect) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('하자 삭제'),
        content: const Text('이 하자를 삭제하시겠습니까?\n관련 사진도 함께 삭제됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('삭제'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      debugPrint('🗑️ 하자 삭제 시작: 순번 ${defect.orderIndex} - ${defect.content}');

      // 로컬 리스트에서 즉시 삭제 및 순번 재정렬
      await _deleteAndReorderLocal(defect);

      // 사진 파일들 삭제
      if (defect.closeUpPhoto != null) {
        await CameraService.instance.deletePhoto(defect.closeUpPhoto!);
      }
      if (defect.widePhoto != null) {
        await CameraService.instance.deletePhoto(defect.widePhoto!);
      }

      // SyncService를 통해 서버에서도 삭제
      final success = await SyncService.instance.deleteDefect(
        widget.apartment.id,
        defect.id,
      );
      if (success) {
        debugPrint('✅ 하자 삭제 완료: ${defect.content}');
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('하자가 삭제되었습니다.')));
        }
      } else {
        // 서버 삭제 실패 시 로컬 리스트 복원
        _loadDefects();
      }
    }
  }

  // 로컬 리스트에서 하자 삭제 및 순번 재정렬 (UI 즉시 반영)
  Future<void> _deleteAndReorderLocal(Defect defectToDelete) async {
    try {
      debugPrint('🔄 로컬 삭제 및 재정렬 시작: 순번 ${defectToDelete.orderIndex}');

      // 새로운 리스트 생성 (삭제된 하자 제외)
      List<Defect> updatedDefects = [];
      List<Defect> defectsToSave = [];

      for (final defect in _defects) {
        if (defect.id != defectToDelete.id) {
          if (defect.orderIndex > defectToDelete.orderIndex) {
            // 삭제된 하자보다 큰 순번은 1 감소
            final updatedDefect = Defect(
              id: defect.id,
              apartmentId: defect.apartmentId,
              space: defect.space,
              location: defect.location,
              content: defect.content,
              closeUpPhoto: defect.closeUpPhoto,
              widePhoto: defect.widePhoto,
              orderIndex: defect.orderIndex - 1,
              createdAt: defect.createdAt,
            );
            updatedDefects.add(updatedDefect);
            defectsToSave.add(updatedDefect);
            debugPrint(
              '📝 순번 변경: ${defect.orderIndex} → ${updatedDefect.orderIndex} (${defect.content})',
            );
          } else {
            // 삭제된 하자보다 작은 순번은 그대로
            updatedDefects.add(defect);
          }
        }
      }

      // 로컬 리스트 즉시 업데이트 (UI 반영)
      setState(() {
        _defects = updatedDefects;
        // orderIndex 순으로 정렬
        _defects.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      });

      debugPrint('🔄 UI 업데이트 완료: ${_defects.length}개 하자 표시');

      // 순번이 변경된 하자들을 데이터베이스에 저장
      for (final defect in defectsToSave) {
        await SyncService.instance.saveDefect(defect);
        debugPrint('💾 순번 저장 완료: ${defect.orderIndex} - ${defect.content}');
      }

      debugPrint('✅ 로컬 삭제 및 재정렬 완료: ${defectsToSave.length}개 순번 업데이트');
    } catch (e) {
      debugPrint('⚠️ 로컬 삭제 및 재정렬 중 오류: $e');
    }
  }

  // 사진 위젯 빌드 (개선된 로딩 및 오류 처리)
  Future<Widget> _buildPhotoWidget(String photoPath) async {
    try {
      debugPrint('📸 사진 로딩 시도: $photoPath');

      final file = File(photoPath);

      // 파일 존재 확인
      if (await file.exists()) {
        debugPrint('✅ 사진 파일 존재 확인: $photoPath');

        // 파일 크기 확인
        final fileSize = await file.length();
        debugPrint('📊 파일 크기: $fileSize bytes');

        if (fileSize == 0) {
          debugPrint('⚠️ 파일이 비어있음: $photoPath');
          return _buildEmptyPhotoWidget();
        }

        return InkWell(
          onTap: () => _showImageViewer(photoPath),
          child: Image.file(
            file,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              debugPrint('💥 이미지 로딩 오류: $error');
              return _buildErrorPhotoWidget();
            },
          ),
        );
      } else {
        debugPrint('❌ 사진 파일이 존재하지 않음: $photoPath');
        return _buildMissingPhotoWidget(photoPath);
      }
    } catch (e) {
      debugPrint('💥 사진 위젯 빌드 오류: $e');
      return _buildErrorPhotoWidget();
    }
  }

  Widget _buildEmptyPhotoWidget() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.grey[100],
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_not_supported, color: Colors.grey[400], size: 32),
          const SizedBox(height: 4),
          Text('빈 파일', style: TextStyle(color: Colors.grey[500], fontSize: 10)),
        ],
      ),
    );
  }

  Widget _buildErrorPhotoWidget() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.red[50],
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image, color: Colors.red[300], size: 32),
          const SizedBox(height: 4),
          Text('로딩 실패', style: TextStyle(color: Colors.red[400], fontSize: 10)),
        ],
      ),
    );
  }

  Widget _buildMissingPhotoWidget(String photoPath) {
    return SmartPhotoWidget(
      photoPath: photoPath,
      width: double.infinity,
      height: double.infinity,
      onPhotoRestored: (restoredPath) {
        if (restoredPath != null) {
          // 사진이 복원되면 하자 리스트 새로고침
          _loadDefects();
        }
      },
    );
  }

  // 사진 복원 시도 (갤러리에서 찾기)
  Future<void> _tryRestorePhoto(String originalPath) async {
    try {
      debugPrint('🔍 사진 복원 시도: $originalPath');

      // 파일명에서 정보 추출
      final fileName = originalPath.split('/').last;
      debugPrint('📁 파일명: $fileName');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('갤러리에서 "$fileName" 사진을 선택해주세요'),
            duration: const Duration(seconds: 3),
          ),
        );
      }

      // 갤러리에서 사진 복원 시도
      final restoredPath = await CameraService.instance.restorePhotoFromGallery(
        fileName,
      );

      if (restoredPath != null) {
        debugPrint('✅ 사진 복원 성공: $restoredPath');

        // 하자 데이터 업데이트 (사진 경로 수정)
        await _updateDefectPhotoPath(originalPath, restoredPath);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('사진이 성공적으로 복원되었습니다!'),
              backgroundColor: Colors.green,
              action: SnackBarAction(
                label: '새로고침',
                textColor: Colors.white,
                onPressed: () => _loadDefects(),
              ),
            ),
          );
        }

        // 목록 새로고침
        _loadDefects();
      } else {
        debugPrint('❌ 사진 복원 취소됨');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('사진 복원이 취소되었습니다.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('💥 사진 복원 시도 중 오류: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('사진 복원 중 오류가 발생했습니다: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // 하자 데이터의 사진 경로 업데이트
  Future<void> _updateDefectPhotoPath(String oldPath, String newPath) async {
    try {
      debugPrint('🔄 하자 사진 경로 업데이트: $oldPath → $newPath');

      // 해당 사진 경로를 가진 하자 찾기
      for (final defect in _defects) {
        bool needsUpdate = false;
        String? newCloseUpPhoto = defect.closeUpPhoto;
        String? newWidePhoto = defect.widePhoto;

        if (defect.closeUpPhoto == oldPath) {
          newCloseUpPhoto = newPath;
          needsUpdate = true;
          debugPrint('📝 근경 사진 경로 업데이트: ${defect.id}');
        }

        if (defect.widePhoto == oldPath) {
          newWidePhoto = newPath;
          needsUpdate = true;
          debugPrint('📝 원경 사진 경로 업데이트: ${defect.id}');
        }

        if (needsUpdate) {
          final updatedDefect = Defect(
            id: defect.id,
            apartmentId: defect.apartmentId,
            space: defect.space,
            location: defect.location,
            content: defect.content,
            closeUpPhoto: newCloseUpPhoto,
            widePhoto: newWidePhoto,
            orderIndex: defect.orderIndex,
            createdAt: defect.createdAt,
          );

          await SyncService.instance.saveDefect(updatedDefect);
          debugPrint('💾 하자 데이터 업데이트 완료: ${defect.id}');
        }
      }
    } catch (e) {
      debugPrint('💥 하자 사진 경로 업데이트 중 오류: $e');
    }
  }

  Future<void> _showImageViewer(String imagePath) async {
    final imageFile = File(imagePath);
    if (await imageFile.exists() && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FullScreenImageViewer(imageFile: imageFile),
        ),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('이미지 파일을 찾을 수 없습니다.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.apartment.displayName)),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // 아파트 정보 헤더
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.blue[50],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '하자 리스트',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '총 ${_defects.length}개의 하자',
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),

                // 하자 목록
                Expanded(
                  child: _defects.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          onRefresh: _loadDefects,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _defects.length,
                            itemBuilder: (context, index) {
                              final defect = _defects[index];
                              return _buildDefectCard(defect);
                            },
                          ),
                        ),
                ),

                // 하단 버튼들
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withValues(alpha: 0.2),
                        spreadRadius: 1,
                        blurRadius: 4,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final result = await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => DefectFormScreen(
                                  apartment: widget.apartment,
                                ),
                              ),
                            );
                            if (result == true) {
                              _loadDefects(); // 새로고침
                            }
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('하자 추가'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => EquipmentInspectionScreen(
                                  apartment: widget.apartment,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.engineering),
                          label: const Text('장비점검 추가'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final result = await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => ReportGenerationScreen(
                                  apartment: widget.apartment,
                                ),
                              ),
                            );
                            if (result == true) {
                              _loadDefects();
                            }
                          },
                          icon: const Icon(Icons.description),
                          label: const Text('보고서 생성'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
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

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.warning_amber_outlined, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            '등록된 하자가 없습니다',
            style: TextStyle(fontSize: 18, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(
            '+ 버튼을 눌러 첫 번째 하자를 추가하세요',
            style: TextStyle(fontSize: 14, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _buildDefectCard(Defect defect) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 헤더 (공간, 메뉴)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        defect.space,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        defect.location,
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton(
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit, size: 18),
                          SizedBox(width: 8),
                          Text('수정'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete, size: 18, color: Colors.red),
                          SizedBox(width: 8),
                          Text('삭제', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                  onSelected: (value) async {
                    if (value == 'edit') {
                      final result = await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => DefectFormScreen(
                            apartment: widget.apartment,
                            defect: defect,
                          ),
                        ),
                      );
                      if (result == true) {
                        _loadDefects();
                      }
                    } else if (value == 'delete') {
                      _deleteDefect(defect);
                    }
                  },
                ),
              ],
            ),

            const SizedBox(height: 12),

            // 하자 내용
            Text(defect.content, style: const TextStyle(fontSize: 15)),

            const SizedBox(height: 12),

            // 사진들
            Row(
              children: [
                // 근경 사진
                Expanded(
                  child: _buildPhotoSection('근경사진', defect.closeUpPhoto),
                ),
                const SizedBox(width: 12),
                // 원경 사진
                Expanded(child: _buildPhotoSection('원경사진', defect.widePhoto)),
              ],
            ),

            const SizedBox(height: 8),

            // 등록일
            Text(
              '등록일: ${DateFormat('yyyy-MM-dd HH:mm').format(defect.createdAt)}',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoSection(String title, String? photoPath) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        // 7:5 비율 컨테이너
        AspectRatio(
          aspectRatio: 7 / 5, // 1.4
          child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey[300]!),
            borderRadius: BorderRadius.circular(8),
          ),
          child: photoPath != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                    child: FutureBuilder<Widget>(
                      future: _buildPhotoWidget(photoPath),
                    builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          );
                        }

                        if (snapshot.hasData) {
                          return snapshot.data!;
                        }

                        return const Center(
                          child: Icon(Icons.broken_image, color: Colors.grey),
                        );
                    },
                  ),
                )
              : Center(
                  child: Icon(
                    Icons.image_not_supported,
                    color: Colors.grey[400],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
} 
