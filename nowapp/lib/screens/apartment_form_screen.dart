import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/apartment.dart';
import '../services/sync_service.dart';
import '../services/local_storage_service.dart';
import '../services/camera_service.dart';
import 'dart:io';

class ApartmentFormScreen extends StatefulWidget {
  final Apartment? apartment; // null이면 새로 추가, 값이 있으면 수정

  const ApartmentFormScreen({
    super.key,
    this.apartment,
  });

  @override
  State<ApartmentFormScreen> createState() => _ApartmentFormScreenState();
}

class _ApartmentFormScreenState extends State<ApartmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _complexNameController = TextEditingController();
  final _dongController = TextEditingController();
  final _hoController = TextEditingController();
  final _typeController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _phoneNumberController = TextEditingController();
  
  DateTime _selectedDate = DateTime.now();
  String? _floorPlanImagePath;
  bool _isLoading = false;

  final CameraService _cameraService = CameraService.instance;

  @override
  void initState() {
    super.initState();
    if (widget.apartment != null) {
      _loadApartmentData();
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

  void _loadApartmentData() {
    final apt = widget.apartment!;
    _complexNameController.text = apt.complexName;
    _dongController.text = apt.dong;
    _hoController.text = apt.ho;
    _typeController.text = apt.type;
    _ownerNameController.text = apt.ownerName;
    _phoneNumberController.text = apt.phoneNumber;
    _selectedDate = apt.inspectionDate;
    _floorPlanImagePath = apt.floorPlanImage;
  }

  @override
  void dispose() {
    _complexNameController.dispose();
    _dongController.dispose();
    _hoController.dispose();
    _typeController.dispose();
    _ownerNameController.dispose();
    _phoneNumberController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      locale: const Locale('ko', 'KR'),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickFloorPlanImage() async {
    try {
      // 권한이 영구적으로 거부되었는지 확인
      final isPermanentlyDenied = await _cameraService.isPermissionPermanentlyDenied();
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
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('카메라로 촬영'),
                  onTap: () async {
                    Navigator.pop(context);
                    final imageFile = await _cameraService.takePicture();
                    if (imageFile != null && mounted) {
                      setState(() {
                        _floorPlanImagePath = imageFile.path;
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
                    if (imageFile != null && mounted) {
                      setState(() {
                        _floorPlanImagePath = imageFile.path;
                      });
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('이미지 선택 중 오류가 발생했습니다: $e')),
        );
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

  Future<void> _saveApartment() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final user = await LocalStorageService.instance.getUser();
      if (user == null) {
        throw Exception('사용자 정보를 찾을 수 없습니다.');
      }

      final apartment = Apartment(
        id: widget.apartment?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        complexName: _complexNameController.text.trim(),
        dong: _dongController.text.trim(),
        ho: _hoController.text.trim(),
        type: _typeController.text.trim(),
        ownerName: _ownerNameController.text.trim(),
        phoneNumber: _phoneNumberController.text.trim(),
        floorPlanImage: _floorPlanImagePath,
        inspectionDate: _selectedDate,
        createdAt: widget.apartment?.createdAt ?? DateTime.now(),
      );

      // 아파트 저장 (로컬 전용 - 서버 저장 안함)
      final success = await SyncService.instance.saveApartment(apartment);
      
      if (!success) {
        throw Exception('아파트 저장에 실패했습니다.');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.apartment == null ? '아파트가 추가되었습니다.' : '아파트 정보가 수정되었습니다.'),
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
          widget.apartment == null ? '새 집수 추가' : '집수 정보 수정',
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
              // 단지명
              _buildInputField(
                controller: _complexNameController,
                label: '단지명',
                icon: Icons.apartment,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '단지명을 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 동
              _buildInputField(
                controller: _dongController,
                label: '동',
                icon: Icons.business,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '동을 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 호
              _buildInputField(
                controller: _hoController,
                label: '호',
                icon: Icons.door_front_door,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '호를 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 타입
              _buildInputField(
                controller: _typeController,
                label: '타입',
                icon: Icons.category,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '타입을 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 세대주 성함
              _buildInputField(
                controller: _ownerNameController,
                label: '세대주 성함',
                icon: Icons.person,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '세대주 성함을 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // 전화번호
              _buildInputField(
                controller: _phoneNumberController,
                label: '전화번호',
                icon: Icons.phone,
                keyboardType: TextInputType.phone,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '전화번호를 입력해주세요';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // 건립평면 이미지
              const Text(
                '건립평면 이미지',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: _floorPlanImagePath != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: _buildImageWidget(_floorPlanImagePath!),
                      )
                    : InkWell(
                        onTap: _pickFloorPlanImage,
                        borderRadius: BorderRadius.circular(12),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate,
                              size: 48,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 8),
                            Text(
                              '건립평면 이미지 선택',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              if (_floorPlanImagePath != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _pickFloorPlanImage,
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text('이미지 변경'),
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // 검수 날짜
              InkWell(
                onTap: _selectDate,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today,
                        color: Colors.blue[600],
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        '검수 날짜',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        DateFormat('yyyy년 MM월 dd일').format(_selectedDate),
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey[700],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: Colors.grey[400],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // 저장 버튼
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveApartment,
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
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        )
                      : Text(
                          widget.apartment == null ? '집수 추가' : '수정 완료',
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

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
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
          keyboardType: keyboardType,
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
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
      ],
    );
  }

  Widget _buildImageWidget(String imagePath) {
    return FutureBuilder<bool>(
      future: File(imagePath).exists(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }
        
        if (snapshot.hasData && snapshot.data == true) {
          return Image.file(
            File(imagePath),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              print('이미지 로드 오류: $error');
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
          Icon(
            Icons.broken_image,
            size: 48,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 8),
          Text(
            '이미지를 불러올 수 없습니다',
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _pickFloorPlanImage,
            child: const Text('다시 선택'),
          ),
        ],
      ),
    );
  }
} 