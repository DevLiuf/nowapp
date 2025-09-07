import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/defect.dart';
import '../models/apartment.dart';
import '../services/camera_service.dart';
import '../services/sync_service.dart';
import '../services/local_storage_service.dart';
import '../widgets/custom_camera_screen.dart';
import 'dart:io';

class DefectFormScreen extends StatefulWidget {
  final Apartment apartment;
  final Defect? defect; // null이면 새로 추가, 값이 있으면 수정

  const DefectFormScreen({super.key, required this.apartment, this.defect});

  @override
  State<DefectFormScreen> createState() => _DefectFormScreenState();
}

class _DefectFormScreenState extends State<DefectFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _locationController = TextEditingController();
  final _contentController = TextEditingController();
  final _customSpaceController = TextEditingController();
  
  String _selectedSpace = '';
  String? _closeUpPhotoPath;
  String? _widePhotoPath;
  bool _isLoading = false;
  bool _showCustomSpaceInput = false;

  // 사진 출처 구분 (true: 카메라 촬영, false: 갤러리 선택)
  bool _closeUpFromCamera = false;
  bool _wideFromCamera = false;

  final CameraService _cameraService = CameraService.instance;

  // 기본 공간 목록 (스크린샷 참고)
  final List<String> _defaultSpaces = [
    '현관',
    '거실',
    '침실1',
    '침실2',
    '침실3',
    '화장실',
    '주방',
    '팬트리',
  ];

  // 아파트별 공간 리스트 (동적으로 관리)
  List<String> _apartmentSpaces = [];

  @override
  void initState() {
    super.initState();
    _loadApartmentSpaces();
    if (widget.defect != null) {
      _loadDefectData();
    }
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

  // 아파트 공간 리스트 불러오기
  Future<void> _loadApartmentSpaces() async {
    try {
      final spaces = await LocalStorageService.instance.getApartmentSpaces(widget.apartment.id);
      if (mounted) {
        setState(() {
          _apartmentSpaces = spaces;
        });
      }
      debugPrint('🏠 아파트 공간 리스트 로드 완료: ${spaces.join(', ')}');
    } catch (e) {
      debugPrint('❌ 아파트 공간 리스트 로드 실패: $e');
    }
  }

  // 공간 추가 다이얼로그
  Future<void> _showAddSpaceDialog() async {
    final TextEditingController spaceController = TextEditingController();
    
    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('공간 추가'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('새로운 공간명을 입력해주세요.'),
              const SizedBox(height: 16),
              TextField(
                controller: spaceController,
                decoration: const InputDecoration(
                  labelText: '공간명',
                  hintText: '예: 서재, 다용도실',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
                onSubmitted: (value) async {
                  if (value.trim().isNotEmpty) {
                    await _addNewSpace(value.trim());
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () async {
                if (spaceController.text.trim().isNotEmpty) {
                  await _addNewSpace(spaceController.text.trim());
                  Navigator.of(context).pop();
                }
              },
              child: const Text('추가'),
            ),
          ],
        );
      },
    );
  }

  // 새 공간 추가
  Future<void> _addNewSpace(String spaceName) async {
    try {
      // 중복 체크
      if (_apartmentSpaces.contains(spaceName) || _defaultSpaces.contains(spaceName)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('이미 존재하는 공간입니다: $spaceName'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // 아파트 공간 리스트에 추가
      await LocalStorageService.instance.addSpaceToApartment(widget.apartment.id, spaceName);
      
      // UI 갱신
      await _loadApartmentSpaces();
      
      // 새로 추가된 공간을 선택
      setState(() {
        _selectedSpace = spaceName;
        _showCustomSpaceInput = false;
        _customSpaceController.clear();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('공간이 추가되었습니다: $spaceName'),
            backgroundColor: Colors.green,
          ),
        );
      }
      
      debugPrint('✅ 새 공간 추가 완료: $spaceName');
    } catch (e) {
      debugPrint('❌ 공간 추가 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('공간 추가 중 오류가 발생했습니다: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _loadDefectData() {
    final defect = widget.defect!;
    _selectedSpace = defect.space;
    _locationController.text = defect.location;
    _contentController.text = defect.content;
    _closeUpPhotoPath = defect.closeUpPhoto;
    _widePhotoPath = defect.widePhoto;
    
    // 기존 하자는 이미 저장된 사진이므로 갤러리에 다시 저장하지 않음
    _closeUpFromCamera = false;
    _wideFromCamera = false;

    // 사용자 정의 공간인지 확인 (기본 공간 + 아파트별 공간 모두 체크)
    if (!_defaultSpaces.contains(_selectedSpace) && !_apartmentSpaces.contains(_selectedSpace)) {
      _showCustomSpaceInput = true;
      _customSpaceController.text = _selectedSpace;
      _selectedSpace = '';
    }
  }

  @override
  void dispose() {
    _locationController.dispose();
    _contentController.dispose();
    _customSpaceController.dispose();
    super.dispose();
  }

  Future<void> _takePicture(bool isCloseUp) async {
    try {
      // 권한이 영구적으로 거부되었는지 확인
      final isPermanentlyDenied = await _cameraService
          .isPermissionPermanentlyDenied();
      if (isPermanentlyDenied) {
        if (mounted) {
          _showPermissionDeniedDialog();
        }
        return;
      }

      final hasPermission = await _cameraService.requestPermissions();
      if (!hasPermission) {
        if (mounted) {
          _showPermissionDeniedDialog();
        }
        return;
      }
      
      if (!mounted) return;
      
      showModalBottomSheet(
        context: context,
        builder: (BuildContext context) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    isCloseUp ? '근경 사진 촬영' : '원경 사진 촬영',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('카메라로 촬영 (가이드박스)'),
                  onTap: () async {
                    Navigator.pop(context);
                    // 새로운 커스텀 카메라 화면으로 이동
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            CustomCameraScreen(isCloseUp: isCloseUp),
                      ),
                    );

                    if (result != null && mounted) {
                        setState(() {
                          if (isCloseUp) {
                          _closeUpPhotoPath = result;
                          _closeUpFromCamera = true; // 카메라로 촬영
                          } else {
                          _widePhotoPath = result;
                          _wideFromCamera = true; // 카메라로 촬영
                          }
                        });
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('갤러리에서 선택'),
                  onTap: () async {
                    Navigator.pop(context);
                    final imageFile = await _cameraService.pickFromGallery();
                    if (imageFile != null) {
                      // 7:5 비율로 크롭
                      final croppedFile = await _cameraService.cropImageTo7x5(
                        imageFile,
                      );
                      if (croppedFile != null && mounted) {
                        setState(() {
                          if (isCloseUp) {
                            _closeUpPhotoPath = croppedFile.path;
                            _closeUpFromCamera = false; // 갤러리에서 선택
                          } else {
                            _widePhotoPath = croppedFile.path;
                            _wideFromCamera = false; // 갤러리에서 선택
                          }
                        });
                      }
                    }
                  },
                ),
              ],
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('사진 촬영 중 오류가 발생했습니다: $e')));
      }
    }
  }

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('카메라 권한 필요'),
          content: const Text(
            '사진을 촬영하거나 선택하려면 카메라와 사진 접근 권한이 필요합니다.\n\n'
            '설정 > 개인정보 보호 및 보안 > 카메라/사진에서 NOWAPP의 접근을 허용해주세요.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await openAppSettings();
              },
              child: const Text('설정으로 이동'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveDefect() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // 공간 선택 검증
    String finalSpace;
    if (_showCustomSpaceInput) {
      if (_customSpaceController.text.trim().isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('공간을 입력해주세요')));
        return;
      }
      finalSpace = _customSpaceController.text.trim();
      
      // 사용자 정의 공간을 아파트의 공간 리스트에 추가
      try {
        await LocalStorageService.instance.addSpaceToApartment(widget.apartment.id, finalSpace);
        debugPrint('✅ 사용자 정의 공간을 아파트 리스트에 추가: $finalSpace');
      } catch (e) {
        debugPrint('⚠️ 공간 리스트 추가 실패 (계속 진행): $e');
      }
    } else {
      if (_selectedSpace.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('공간을 선택해주세요')));
        return;
      }
      finalSpace = _selectedSpace;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // 기존 하자들을 조회하여 다음 순서 계산 (로컬 우선)
      debugPrint('🔍 하자 저장 시작 (아파트 ID: ${widget.apartment.id})');
      final existingDefects = await SyncService.instance.getDefects(
        widget.apartment.id,
      );
      debugPrint('📋 기존 하자 개수: ${existingDefects.length}개');
      for (int i = 0; i < existingDefects.length; i++) {
        debugPrint(
          '  기존 하자 ${i + 1}: Order=${existingDefects[i].orderIndex}, 내용=${existingDefects[i].content}',
        );
      }

      final nextOrderIndex =
          widget.defect?.orderIndex ?? (existingDefects.length + 1);
      debugPrint(
        '📝 ${widget.defect == null ? "새" : "수정"} 하자 Order Index: $nextOrderIndex',
      );

      // 사진 파일들을 최종 저장 (갤러리 포함)
      String? finalCloseUpPath;
      String? finalWidePath;

      if (_closeUpPhotoPath != null) {
        debugPrint('📸 근경 사진 저장 시작: $_closeUpPhotoPath');
        finalCloseUpPath = await _cameraService.savePhotoToAppDirectory(
          File(_closeUpPhotoPath!),
          nextOrderIndex,
          finalSpace,
          _locationController.text.trim(),
          _contentController.text.trim(),
          '근경',
          widget.apartment.complexName,
          widget.apartment.dong,
          widget.apartment.ho,
          saveToGallery: _closeUpFromCamera, // 카메라로 촬영한 경우만 갤러리 저장
        );
        debugPrint('📸 근경 사진 최종 경로: $finalCloseUpPath');
      }

      if (_widePhotoPath != null) {
        debugPrint('📸 원경 사진 저장 시작: $_widePhotoPath');
        finalWidePath = await _cameraService.savePhotoToAppDirectory(
          File(_widePhotoPath!),
          nextOrderIndex,
          finalSpace,
          _locationController.text.trim(),
          _contentController.text.trim(),
          '원경',
          widget.apartment.complexName,
          widget.apartment.dong,
          widget.apartment.ho,
          saveToGallery: _wideFromCamera, // 카메라로 촬영한 경우만 갤러리 저장
        );
        debugPrint('📸 원경 사진 최종 경로: $finalWidePath');
      }

      final defect = Defect(
        id:
            widget.defect?.id ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        apartmentId: widget.apartment.id,
        space: finalSpace,
        location: _locationController.text.trim(),
        content: _contentController.text.trim(),
        closeUpPhoto: finalCloseUpPath,
        widePhoto: finalWidePath,
        orderIndex: nextOrderIndex,
        createdAt: widget.defect?.createdAt ?? DateTime.now(),
      );

      debugPrint('💾 하자 객체 생성 완료:');
      debugPrint('  ID: ${defect.id}');
      debugPrint('  Order: ${defect.orderIndex}');
      debugPrint('  공간: ${defect.space}');
      debugPrint('  위치: ${defect.location}');
      debugPrint('  내용: ${defect.content}');
      debugPrint('  근경: ${defect.closeUpPhoto}');
      debugPrint('  원경: ${defect.widePhoto}');

      // SyncService를 통해 로컬과 서버에 저장
      debugPrint('💾 SyncService.saveDefect 호출 시작');
      final success = await SyncService.instance.saveDefect(defect);
      debugPrint('💾 SyncService.saveDefect 결과: $success');

      if (!success) {
        throw Exception('하자 저장 실패');
      }

      // 저장 후 검증
      debugPrint('🔍 저장 후 검증 시작');
      final savedDefects = await SyncService.instance.getDefects(
        widget.apartment.id,
      );
      debugPrint('📋 저장 후 하자 개수: ${savedDefects.length}개');
      for (int i = 0; i < savedDefects.length; i++) {
        debugPrint(
          '  저장 후 하자 ${i + 1}: Order=${savedDefects[i].orderIndex}, ID=${savedDefects[i].id}, 내용=${savedDefects[i].content}',
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.defect == null ? '하자가 추가되었습니다.' : '하자 정보가 수정되었습니다.',
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true); // 성공 시 true 반환
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('저장 중 오류가 발생했습니다: $e'),
            backgroundColor: Colors.red,
          ),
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
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text(
          widget.defect == null ? '하자 추가' : '하자 수정',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.blue[600],
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 공간 선택
              const Text(
                '공간',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // 아파트별 공간들 (새로 추가된 공간들)
                  ..._apartmentSpaces.map((space) => _buildSpaceChip(space)),
                  // 기본 공간들
                  ..._defaultSpaces.map((space) => _buildSpaceChip(space)),
                  // 공간 추가 버튼
                  _buildAddSpaceChip(),
                ],
              ),
              
              // 사용자 정의 공간 입력
              if (_showCustomSpaceInput) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _customSpaceController,
                  decoration: InputDecoration(
                    labelText: '공간명 입력',
                    prefixIcon: Icon(Icons.room, color: Colors.blue[600]),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.blue[600]!,
                        width: 2,
                      ),
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        setState(() {
                          _showCustomSpaceInput = false;
                          _customSpaceController.clear();
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (_showCustomSpaceInput &&
                        (value == null || value.trim().isEmpty)) {
                      return '공간명을 입력해주세요';
                    }
                    return null;
                  },
                ),
              ],
              
              const SizedBox(height: 24),

              // 위치
              _buildInputField(
                controller: _locationController,
                label: '위치',
                icon: Icons.location_on,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '위치를 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 하자 내용
              _buildInputField(
                controller: _contentController,
                label: '하자 내용',
                icon: Icons.warning,
                maxLines: 3,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '하자 내용을 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // 하자 사진
              const Text(
                '하자 사진',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 16),

              // 근경 사진
              _buildPhotoSection(
                title: '근경 사진',
                subtitle: '하자를 가까이서 촬영한 사진',
                imagePath: _closeUpPhotoPath,
                onTap: () => _takePicture(true),
                icon: Icons.zoom_in,
              ),
              const SizedBox(height: 16),

              // 원경 사진
              _buildPhotoSection(
                title: '원경 사진',
                subtitle: '하자 위치를 멀리서 촬영한 사진',
                imagePath: _widePhotoPath,
                onTap: () => _takePicture(false),
                icon: Icons.zoom_out,
              ),
              const SizedBox(height: 32),

              // 저장 버튼
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveDefect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue[600],
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        )
                      : Text(
                          widget.defect == null ? '하자 추가' : '수정 완료',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpaceChip(String space) {
    final isSelected = _selectedSpace == space && !_showCustomSpaceInput;
    return FilterChip(
      label: Text(space),
      selected: isSelected,
      onSelected: (bool selected) {
        setState(() {
          _selectedSpace = selected ? space : '';
          _showCustomSpaceInput = false;
          _customSpaceController.clear();
        });
      },
      selectedColor: Colors.blue[100],
      checkmarkColor: Colors.blue[600],
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? Colors.blue[600]! : Colors.grey[300]!,
        ),
      ),
    );
  }

  Widget _buildAddSpaceChip() {
    return FilterChip(
      label: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add, size: 16),
          SizedBox(width: 4),
          Text('공간 추가'),
        ],
      ),
      selected: false,
      onSelected: (bool selected) {
        _showAddSpaceDialog();
      },
      selectedColor: Colors.blue[100],
      checkmarkColor: Colors.blue[600],
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: Colors.grey[300]!,
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          validator: validator,
          maxLines: maxLines,
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: Colors.blue[600]),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.blue[600]!, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.red),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoSection({
    required String title,
    required String subtitle,
    required String? imagePath,
    required VoidCallback onTap,
    required IconData icon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Icon(icon, color: Colors.blue[600], size: 20),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ],
                ),
                const Spacer(),
                if (imagePath != null)
                  IconButton(
                    onPressed: onTap,
                    icon: const Icon(Icons.edit, size: 18),
                  ),
              ],
            ),
          ),
          // 7:5 비율로 사진 표시
          AspectRatio(
            aspectRatio: 7 / 5, // 1.4
            child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(12),
                bottomRight: Radius.circular(12),
              ),
            ),
            child: imagePath != null
                ? ClipRRect(
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                    child: _buildImageWidget(imagePath),
                  )
                : InkWell(
                    onTap: onTap,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                          Icon(Icons.camera_alt, size: 32, color: Colors.grey),
                        SizedBox(height: 8),
                        Text(
                          '사진 촬영 또는 선택',
                            style: TextStyle(color: Colors.grey, fontSize: 14),
                          ),
                        ],
                        ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageWidget(String imagePath) {
    return FutureBuilder<bool>(
      future: File(imagePath).exists(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        
        if (snapshot.hasData && snapshot.data == true) {
          return Image.file(
            File(imagePath),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              debugPrint('이미지 로드 오류: $error');
              return _buildImageErrorWidget();
            },
          );
        } else {
          return _buildImageErrorWidget();
        }
      },
    );
  }

  Widget _buildImageErrorWidget() {
    return Container(
      color: Colors.grey[100],
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image, size: 32, color: Colors.grey[400]),
          const SizedBox(height: 8),
          Text(
            '이미지를 불러올 수 없습니다',
            style: TextStyle(color: Colors.grey[600], fontSize: 12),
          ),
        ],
      ),
    );
  }
} 
