import 'dart:math';
import 'package:flutter/material.dart';
import '../models/apartment.dart';
import '../models/equipment_inspection.dart';
import '../services/local_storage_service.dart';

class EquipmentInspectionScreen extends StatefulWidget {
  final Apartment apartment;
  final EquipmentInspection? inspection; // null이면 새로 추가, 값이 있으면 수정

  const EquipmentInspectionScreen({
    super.key, 
    required this.apartment,
    this.inspection,
  });

  @override
  State<EquipmentInspectionScreen> createState() => _EquipmentInspectionScreenState();
}

class _EquipmentInspectionScreenState extends State<EquipmentInspectionScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // 현재 공간들 (기본 + 추가)
  List<String> _currentInspectionSpaces = [];
  List<String> _currentFloorDrainageSpaces = [];
  final _customInspectionController = TextEditingController();
  final _customFloorDrainageController = TextEditingController();
  bool _showCustomInspectionInput = false;
  bool _showCustomFloorDrainageInput = false;
  
  bool _isLoading = false;
  final Random _random = Random();

  // 기본 공간 목록 (InspectionSpaces 상수 사용)
  final List<String> _defaultInspectionSpaces = InspectionSpaces.equipmentSpaces;
  final List<String> _defaultFloorDrainageSpaces = InspectionSpaces.floorDrainageSpaces;

  @override
  void initState() {
    super.initState();
    _loadData();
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkTimeAccess();
    // 화면이 다시 표시될 때마다 최신 데이터 로드
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadData();
      });
    }
  }

  Future<void> _loadData() async {
    if (widget.inspection != null) {
      _loadInspectionData();
    } else {
      // 저장된 장비점검 데이터가 있는지 확인 (SharedPreferences에서 직접 로드)
      try {
        final savedInspection = await LocalStorageService.instance.getEquipmentInspection(widget.apartment.id);
        if (savedInspection != null) {
          debugPrint('📋 SharedPreferences에서 장비점검 데이터 로드');
          setState(() {
            _currentInspectionSpaces = List.from(savedInspection.inspectionSpaces);
            _currentFloorDrainageSpaces = List.from(savedInspection.floorDrainageSpaces);
          });
        } else {
          // 저장된 데이터가 없으면 기본 공간들로 시작
          debugPrint('📋 저장된 장비점검 없음, 기본 공간 사용');
          setState(() {
            _currentInspectionSpaces = List.from(_defaultInspectionSpaces);
            _currentFloorDrainageSpaces = List.from(_defaultFloorDrainageSpaces);
          });
        }
      } catch (e) {
        debugPrint('⚠️ 장비점검 데이터 로드 실패: $e');
        // 오류 시 기본 공간들로 시작
        setState(() {
          _currentInspectionSpaces = List.from(_defaultInspectionSpaces);
          _currentFloorDrainageSpaces = List.from(_defaultFloorDrainageSpaces);
        });
      }
    }
  }

  void _loadInspectionData() {
    final inspection = widget.inspection!;
    
    // 기존 점검 데이터의 공간들 로드
    _currentInspectionSpaces = List.from(inspection.inspectionSpaces);
    _currentFloorDrainageSpaces = List.from(inspection.floorDrainageSpaces);
    
    // 측정값들은 자동 생성되므로 로드하지 않음
  }

  @override
  void dispose() {
    _customInspectionController.dispose();
    _customFloorDrainageController.dispose();
    super.dispose();
  }

  void _addCustomInspectionSpace() {
    final spaceName = _customInspectionController.text.trim();
    if (spaceName.isNotEmpty && !_currentInspectionSpaces.contains(spaceName)) {
      setState(() {
        _currentInspectionSpaces.add(spaceName);
        _customInspectionController.clear();
        _showCustomInspectionInput = false;
      });
    }
  }

  void _addCustomFloorDrainageSpace() {
    final spaceName = _customFloorDrainageController.text.trim();
    if (spaceName.isNotEmpty && !_currentFloorDrainageSpaces.contains(spaceName)) {
      setState(() {
        _currentFloorDrainageSpaces.add(spaceName);
        _customFloorDrainageController.clear();
        _showCustomFloorDrainageInput = false;
      });
    }
  }

  void _removeInspectionSpace(String space) {
    setState(() {
      _currentInspectionSpaces.remove(space);
    });
  }

  void _removeFloorDrainageSpace(String space) {
    setState(() {
      _currentFloorDrainageSpaces.remove(space);
    });
  }

  // 자동 난수 생성 메서드들
  double _generateHchoValue() {
    // 0.04 ~ 0.08 사이의 난수
    return 0.04 + _random.nextDouble() * (0.08 - 0.04);
  }

  double _generateTvocValue() {
    // 0.04 ~ 0.08 사이의 난수
    return 0.04 + _random.nextDouble() * (0.08 - 0.04);
  }

  double _generateRadonValue() {
    // 40 ~ 80 사이의 난수
    return 40.0 + _random.nextDouble() * (80.0 - 40.0);
  }

  Future<void> _saveInspection() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // 기본 공간 + 추가 공간으로 저장되므로 빈 공간도 허용

    setState(() {
      _isLoading = true;
    });

    try {
      // 측정값들 자동 생성 (현재 공간에 대해서만)
      final Map<String, double> hchoValues = {};
      final Map<String, double> tvocValues = {};

      // 현재 점검공간이 있는 경우에만 측정값 생성
      for (final space in _currentInspectionSpaces) {
        hchoValues[space] = _generateHchoValue();
        tvocValues[space] = _generateTvocValue();
      }

      // 라돈은 현재 공간이 있을 때만 생성
      final radonValue = _currentInspectionSpaces.isNotEmpty ? _generateRadonValue() : 0.0;

      // EquipmentInspection 객체 생성
      final inspection = EquipmentInspection(
        id: widget.inspection?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
        apartmentId: widget.apartment.id,
        inspectionDate: DateTime.now(),
        inspectionSpaces: _currentInspectionSpaces,
        floorDrainageSpaces: _currentFloorDrainageSpaces,
        hchoValues: hchoValues,
        tvocValues: tvocValues,
        radonValue: radonValue,
        createdAt: widget.inspection?.createdAt ?? DateTime.now(),
      );

      // SharedPreferences에 직접 저장 (서버 동기화 없이)
      debugPrint('💾 SharedPreferences에 장비점검 저장 시작');
      debugPrint('  아파트 ID: ${widget.apartment.id}');
      debugPrint('  점검공간: ${_currentInspectionSpaces.join(", ")}');
      debugPrint('  바닥구배: ${_currentFloorDrainageSpaces.join(", ")}');
      
      await LocalStorageService.instance.saveEquipmentInspection(inspection);
      debugPrint('✅ SharedPreferences 저장 완료');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.inspection == null ? '장비점검이 추가되었습니다.' : '장비점검 정보가 수정되었습니다.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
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
          widget.inspection == null ? '장비점검 추가' : '장비점검 수정',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.green[600],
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
              // 점검공간 선택
              _buildSectionTitle('점검공간'),
              const SizedBox(height: 8),
              _buildInspectionSpaceSelection(),
              
              // 사용자 정의 점검공간 입력
              if (_showCustomInspectionInput) ...[
                const SizedBox(height: 16),
                _buildCustomSpaceInput(
                  controller: _customInspectionController,
                  labelText: '점검공간명 입력',
                  onAdd: _addCustomInspectionSpace,
                  onCancel: () => setState(() => _showCustomInspectionInput = false),
                ),
              ],
              
              const SizedBox(height: 24),

              // 바닥구배 공간 선택
              _buildSectionTitle('바닥구배 공간'),
              const SizedBox(height: 8),
              _buildFloorDrainageSpaceSelection(),
              
              // 사용자 정의 바닥구배 공간 입력
              if (_showCustomFloorDrainageInput) ...[
                const SizedBox(height: 16),
                _buildCustomSpaceInput(
                  controller: _customFloorDrainageController,
                  labelText: '바닥구배 공간명 입력',
                  onAdd: _addCustomFloorDrainageSpace,
                  onCancel: () => setState(() => _showCustomFloorDrainageInput = false),
                ),
              ],
              
              const SizedBox(height: 24),



              // 저장 버튼
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveInspection,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green[600],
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
                          widget.inspection == null ? '장비점검 추가' : '수정 완료',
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

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: Colors.black87,
      ),
    );
  }

  Widget _buildInspectionSpaceSelection() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        // 현재 공간들
        ..._currentInspectionSpaces.map((space) => _buildRemovableChip(
          space,
          () => _removeInspectionSpace(space),
        )),
        
        // 공간 추가 버튼
        _buildAddSpaceChip(
          isSelected: _showCustomInspectionInput,
          onPressed: () => setState(() => _showCustomInspectionInput = !_showCustomInspectionInput),
        ),
      ],
    );
  }

  Widget _buildFloorDrainageSpaceSelection() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        // 현재 공간들
        ..._currentFloorDrainageSpaces.map((space) => _buildRemovableChip(
          space,
          () => _removeFloorDrainageSpace(space),
        )),
        
        // 공간 추가 버튼
        _buildAddSpaceChip(
          isSelected: _showCustomFloorDrainageInput,
          onPressed: () => setState(() => _showCustomFloorDrainageInput = !_showCustomFloorDrainageInput),
        ),
      ],
    );
  }

  Widget _buildRemovableChip(String space, VoidCallback onRemove) {
    return Chip(
      label: Text(space),
      deleteIcon: const Icon(Icons.close, size: 18),
      onDeleted: onRemove,
      backgroundColor: Colors.green[50],
      side: BorderSide(color: Colors.green[300]!),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }

  Widget _buildAddSpaceChip({required bool isSelected, required VoidCallback onPressed}) {
    return FilterChip(
      label: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add, size: 16),
          SizedBox(width: 4),
          Text('공간 추가'),
        ],
      ),
      selected: isSelected,
      onSelected: (_) => onPressed(),
      selectedColor: Colors.green[100],
      checkmarkColor: Colors.green[600],
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? Colors.green[600]! : Colors.grey[300]!,
        ),
      ),
    );
  }

  Widget _buildCustomSpaceInput({
    required TextEditingController controller,
    required String labelText,
    required VoidCallback onAdd,
    required VoidCallback onCancel,
  }) {
    return Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(
              labelText: labelText,
              prefixIcon: Icon(Icons.room, color: Colors.green[600]),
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
                borderSide: BorderSide(color: Colors.green[600]!, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: onAdd,
          icon: Icon(Icons.check, color: Colors.green[600]),
        ),
        IconButton(
          onPressed: onCancel,
          icon: Icon(Icons.close, color: Colors.grey[600]),
        ),
      ],
    );
  }

  
} 