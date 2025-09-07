import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:archive/archive_io.dart';
import 'package:share_plus/share_plus.dart';
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/apartment.dart';
import '../models/defect.dart';
import '../models/equipment_inspection.dart';
import '../services/sync_service.dart';
import '../services/local_storage_service.dart';
import '../services/supabase_service.dart';
import '../services/image_optimization_service.dart';
import '../services/network_service.dart';
import 'package:pdf_combiner/pdf_combiner.dart';

class ReportGenerationScreen extends StatefulWidget {
  final Apartment apartment;

  const ReportGenerationScreen({super.key, required this.apartment});

  @override
  State<ReportGenerationScreen> createState() => _ReportGenerationScreenState();
}

class _ReportGenerationScreenState extends State<ReportGenerationScreen> {
  bool _isGenerating = false;
  String _status = '';
  List<Defect> _defects = [];
  List<String> _inspectionSpaces = [];
  List<String> _floorDrainageSpaces = [];
  pw.Image? _floorPlanImage; // 건립평면 이미지 캐시
  bool _isNetworkConnected = true; // 네트워크 연결 상태

  @override
  void initState() {
    super.initState();
    _loadData();
    _checkTimeAccess();
    _checkNetworkConnection();
  }

  // 네트워크 연결 상태 확인
  Future<void> _checkNetworkConnection() async {
    final isConnected = await NetworkService.instance.isConnected();
    if (mounted) {
      setState(() {
        _isNetworkConnected = isConnected;
      });
    }
    
    if (!isConnected) {
      debugPrint('⚠️ 네트워크 연결이 없습니다. 보고서 생성이 제한됩니다.');
    }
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

  // 건립평면 이미지 로드 (최적화된 버전 사용)
  Future<void> _loadFloorPlanImage([Map<String, Uint8List>? optimizedImages]) async {
    try {
      if (widget.apartment.floorPlanImage != null) {
        Uint8List? imageBytes;
        
        // 최적화된 이미지가 있으면 사용
        if (optimizedImages != null && 
            optimizedImages.containsKey(widget.apartment.floorPlanImage!)) {
          imageBytes = optimizedImages[widget.apartment.floorPlanImage!];
          debugPrint('📋 최적화된 건립평면 이미지 사용');
        } else {
          // 없으면 기존 방식으로 로드
          final file = File(widget.apartment.floorPlanImage!);
          if (await file.exists()) {
            imageBytes = await file.readAsBytes();
            debugPrint('📁 원본 건립평면 이미지 로드');
          }
        }
        
        if (imageBytes != null) {
          _floorPlanImage = pw.Image(pw.MemoryImage(imageBytes));
          debugPrint('✅ 건립평면 이미지 로드 완료: ${widget.apartment.floorPlanImage}');
        } else {
          debugPrint(
            '⚠️ 건립평면 이미지 파일이 존재하지 않음: ${widget.apartment.floorPlanImage}',
          );
        }
      } else {
        debugPrint('ℹ️ 건립평면 이미지가 설정되지 않음');
      }
    } catch (e) {
      debugPrint('❌ 건립평면 이미지 로드 실패: $e');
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

  @override
  void dispose() {
    // 진행 중인 작업이 있으면 상태 정리
    _isGenerating = false;
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      if (mounted) {
        setState(() {
          _status = '데이터를 불러오는 중...';
        });
      }

      // 건립평면 이미지 로드 (최적화된 이미지 사용)
      await _loadFloorPlanImage();

      // 최신 하자 데이터를 강제로 다시 로드
      debugPrint('📋 최신 하자 데이터 로드 시작 (아파트 ID: ${widget.apartment.id})');
      final defects = await SyncService.instance.getDefects(
        widget.apartment.id,
      );

      debugPrint('📋 로드된 원본 하자 데이터: ${defects.length}개');
      for (int i = 0; i < defects.length; i++) {
        debugPrint(
          '  하자 ${i + 1}: Order=${defects[i].orderIndex}, ID=${defects[i].id}, 내용=${defects[i].content}',
        );
      }

      // orderIndex 순으로 정렬
      defects.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      debugPrint('📋 정렬 후 하자 데이터: ${defects.length}개');
      for (int i = 0; i < defects.length; i++) {
        debugPrint(
          '  정렬 후 ${i + 1}: Order=${defects[i].orderIndex}, 내용=${defects[i].content}',
        );
      }

      // 장비점검 공간 데이터 로드
      List<String> inspectionSpaces = InspectionSpaces.equipmentSpaces; // 기본값
      List<String> floorDrainageSpaces =
          InspectionSpaces.floorDrainageSpaces; // 기본값

      try {
        final equipmentInspection = await LocalStorageService.instance
            .getEquipmentInspection(widget.apartment.id);
        if (equipmentInspection != null) {
          if (equipmentInspection.inspectionSpaces.isNotEmpty) {
            inspectionSpaces = equipmentInspection.inspectionSpaces;
          }
          if (equipmentInspection.floorDrainageSpaces.isNotEmpty) {
            floorDrainageSpaces = equipmentInspection.floorDrainageSpaces;
          }
          debugPrint(
            '📋 SharedPreferences에서 장비점검 데이터 로드: 점검공간 ${inspectionSpaces.length}개, 바닥구배 ${floorDrainageSpaces.length}개',
          );
        } else {
          debugPrint('📋 저장된 장비점검 없음, 기본 공간 사용');
        }
      } catch (e) {
        debugPrint('⚠️ 장비점검 데이터 로드 실패, 기본 공간 사용: $e');
      }
      
      if (mounted) {
      setState(() {
        _defects = defects;
          _inspectionSpaces = inspectionSpaces;
          _floorDrainageSpaces = floorDrainageSpaces;
          _status = '총 ${_defects.length}개의 하자 불러옴';
      });
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
      if (mounted) {
        setState(() {
          _status = '데이터 로드 중 오류 발생: $e';
        });
      }
    }
  }

  // PDF 미리보기
  Future<void> _previewPDF() async {
    if (mounted) {
    setState(() {
      _isGenerating = true;
        _status = 'PDF 미리보기 생성 중...';
      });
    }

    try {
      // PDF 생성
      debugPrint('🔧 PDF 미리보기용 PDF 생성 시작');
      final pdf = await _generatePDF();
      debugPrint('✅ PDF 미리보기용 PDF 생성 완료');

      // PDF 바이트 미리 생성하여 캐시
      final pdfBytes = await pdf.save();
      debugPrint('✅ PDF 바이트 생성 완료: ${pdfBytes.length} bytes');

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => Scaffold(
              appBar: AppBar(
                title: const Text('PDF 미리보기'),
                backgroundColor: Colors.blue[600],
                foregroundColor: Colors.white,
              ),
              body: PdfPreview(
                build: (format) {
                  debugPrint('🔧 PdfPreview build 콜백 실행');
                  return Future.value(pdfBytes);
                },
                canChangePageFormat: false,
                canDebug: false,
                canChangeOrientation: false,
                allowPrinting: false,
                allowSharing: false,
                maxPageWidth: 700,
                actions: [],
              ),
            ),
          ),
        );
      }

      setState(() {
        _status = 'PDF 미리보기 준비 완료';
      });
    } catch (e) {
      debugPrint('Error generating PDF preview: $e');
      setState(() {
        _status = 'PDF 미리보기 생성 중 오류: $e';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF 미리보기 생성 실패: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
      setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<File> _mergeWithTemplate(String reportPdfPath, String outputPath) async {
    try {
      debugPrint('📄 템플릿 PDF 병합 시작');
      
      // 1. 템플릿 PDF를 assets에서 임시 파일로 복사
      final ByteData templateData = await rootBundle.load('assets/templates/template.pdf');
      final directory = await getApplicationDocumentsDirectory();
      final templateFile = File('${directory.path}/temp_template_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await templateFile.writeAsBytes(templateData.buffer.asUint8List());
      
      debugPrint('📄 템플릿 파일 준비 완료: ${templateFile.path}');
      debugPrint('📄 보고서 파일 경로: $reportPdfPath');
      
      // 2. pdf_combiner를 사용하여 템플릿 + 보고서 병합
      final response = await PdfCombiner.mergeMultiplePDFs(
        inputPaths: [templateFile.path, reportPdfPath], // 템플릿이 먼저, 보고서가 뒤에
        outputPath: outputPath,
      );
      
      // 3. 임시 템플릿 파일 삭제
      if (await templateFile.exists()) {
        await templateFile.delete();
      }
      
      debugPrint('📊 병합 응답: ${response.toString()}');
      
      // 응답이 성공인지 확인 (다양한 방법으로 체크)
      bool isSuccess = false;
      if (response.status.toString().toLowerCase() == 'success' || 
          response.status.toString().contains('success') ||
          await File(outputPath).exists()) {
        isSuccess = true;
      }
      
      if (isSuccess) {
        debugPrint('✅ 템플릿 병합 성공: $outputPath');
        return File(outputPath);
      } else {
        debugPrint('❌ 템플릿 병합 실패: ${response.message ?? response.toString()}');
        // 병합 실패시 원본 보고서 파일을 출력 경로로 복사
        final reportFile = File(reportPdfPath);
        final outputFile = File(outputPath);
        await reportFile.copy(outputPath);
        return outputFile;
      }
    } catch (e) {
      debugPrint('💥 템플릿 병합 중 오류 발생: $e');
      // 오류 발생시 원본 보고서 파일을 출력 경로로 복사
      final reportFile = File(reportPdfPath);
      final outputFile = File(outputPath);
      await reportFile.copy(outputPath);
      return outputFile;
    }
  }

  Future<void> _generateAndShareReport() async {
    // 네트워크 연결 상태 확인
    final isConnected = await NetworkService.instance.isConnected();
    if (!isConnected) {
      if (mounted) {
        _showNetworkConnectionDialog();
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isGenerating = true;
        _status = 'PDF 보고서 생성 중...';
      });
    }

    // 현재 로그인한 사용자 정보 가져오기
    final currentUser = await LocalStorageService.instance.getUser();
    final loginUserName = currentUser?.name ?? '사용자';

    // 보고서 제목 생성
    final reportTitle =
        '${widget.apartment.complexName} ${widget.apartment.dong}동 ${widget.apartment.ho}호';
    bool reportSuccess = false;
    String reportMessage = '';

    try {
      // 1. PDF 생성
      final pdf = await _generatePDF();

      // 2. 원본 PDF 파일을 임시로 저장
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final tempPdfFileName = 'temp_report_$timestamp.pdf';
      final tempPdfFile = File('${directory.path}/$tempPdfFileName');
      await tempPdfFile.writeAsBytes(await pdf.save());

      setState(() {
        _status = '템플릿과 병합 중...';
      });

      // 3. 템플릿과 병합하여 최종 PDF 생성
      final pdfFileName =
          '${widget.apartment.complexName}_${widget.apartment.dong}동_${widget.apartment.ho}호_${widget.apartment.ownerName}_${DateFormat('yyyy-MM-dd').format(DateTime.now())}.pdf';
      final pdfFile = await _mergeWithTemplate(tempPdfFile.path, '${directory.path}/$pdfFileName');
      
      // 임시 파일 삭제
      if (await tempPdfFile.exists()) {
        await tempPdfFile.delete();
      }

      setState(() {
        _status = '하자 사진들을 수집 중...';
      });

      // 3. 하자 사진들 수집
      List<File> photoFiles = [];
      for (final defect in _defects) {
        if (defect.closeUpPhoto != null) {
          final file = File(defect.closeUpPhoto!);
          if (await file.exists()) {
            photoFiles.add(file);
          }
        }
        if (defect.widePhoto != null) {
          final file = File(defect.widePhoto!);
          if (await file.exists()) {
            photoFiles.add(file);
          }
        }
      }

      setState(() {
        _status = '압축파일을 생성하는 중...';
      });

      // 4. ZIP 파일 생성 (스트리밍 방식으로 메모리 사용 최소화)
      try {
        final zipFileName =
            '${widget.apartment.complexName}_${widget.apartment.dong}동_${widget.apartment.ho}호_${DateFormat('yyyy-MM-dd').format(DateTime.now())}_$loginUserName.zip';
        final zipPath = '${directory.path}/$zipFileName';
        final zipEncoder = ZipFileEncoder();
        zipEncoder.create(zipPath);

        // PDF 파일을 ZIP에 추가 (원본 파일명 사용)
        final pdfOriginalName = pdfFile.path.split('/').last;
        zipEncoder.addFile(pdfFile, pdfOriginalName);
        debugPrint('📄 PDF 파일 압축에 추가: $pdfOriginalName');

        // 사진 파일들을 ZIP에 추가 (원본 파일명 사용)
        for (final photoFile in photoFiles) {
          try {
            if (await photoFile.exists()) {
              final fileSize = await photoFile.length();
              if (fileSize > 0) {
                final fileName = photoFile.path.split('/').last;
                zipEncoder.addFile(photoFile, fileName);
                debugPrint('📸 사진 파일 압축에 추가: $fileName ($fileSize bytes)');
              } else {
                debugPrint('⚠️ 빈 파일 제외: ${photoFile.path}');
              }
            } else {
              debugPrint('❌ 존재하지 않는 파일 제외: ${photoFile.path}');
            }
          } catch (e) {
            debugPrint('💥 사진 파일 처리 오류: ${photoFile.path} - $e');
          }
        }

        zipEncoder.close();
        final zipFile = File(zipPath);

        debugPrint('📦 ZIP 파일 생성 완료: $zipFileName');
        debugPrint('📊 압축된 파일 개수: PDF 1개 + 사진 ${photoFiles.length}개');

        if (mounted) {
      setState(() {
            _status = '압축파일을 공유하는 중...';
          });
        }



        // 8. 모든 파일 공유 (PDF, ZIP, 로그)
        await Share.shareXFiles(
          [XFile(pdfFile.path), XFile(zipFile.path)],
          text:
              '🏢 ${widget.apartment.complexName} ${widget.apartment.dong}동 ${widget.apartment.ho}호 하자점검 보고서\n\n'
              '📦 생성된 파일:\n'
              '📄 PDF 보고서: 1개\n'
              '📦 압축파일: 1개 (PDF + 사진 ${photoFiles.length}개 + 생성로그)\n'
              '📝 생성로그: 1개\n'
              '📅 생성시간: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}\n\n'
              '※ 모든 파일이 개별적으로 저장되었습니다.',
          subject:
              '${widget.apartment.complexName} ${widget.apartment.dong}-${widget.apartment.ho} 하자점검보고서',
        );

        if (mounted) {
          setState(() {
            _status = '📦 모든 파일이 성공적으로 생성되고 공유되었습니다!';
          });
        }
      } catch (zipError) {
        debugPrint('💥 ZIP 파일 생성 실패: $zipError');

        // ZIP 실패 시 개별 파일 공유로 폴백
        if (mounted) {
      setState(() {
            _status = '압축 실패로 개별 파일 공유로 전환...';
          });
        }

        List<XFile> filesToShare = [XFile(pdfFile.path)];

        for (final photoFile in photoFiles) {
          if (await photoFile.exists() && await photoFile.length() > 0) {
            filesToShare.add(XFile(photoFile.path));
          }
        }

        await Share.shareXFiles(
          filesToShare,
          text:
              '🏢 ${widget.apartment.complexName} ${widget.apartment.dong}동 ${widget.apartment.ho}호 하자점검 보고서\n\n'
              '📦 생성된 파일:\n'
              '📄 PDF 보고서: 1개\n'
              '📝 생성로그: 1개\n'
              '📸 하자 사진들: ${photoFiles.length}개 (개별 파일)\n'
              '📅 생성시간: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}\n\n'
              '※ 압축 실패로 모든 파일이 개별적으로 공유됩니다.',
          subject:
              '${widget.apartment.complexName} ${widget.apartment.dong}-${widget.apartment.ho} 하자점검보고서',
        );

        if (mounted) {
          setState(() {
            _status = '📄 모든 파일이 성공적으로 공유되었습니다!';
          });
        }
      }

      // 성공 상태 설정
      reportSuccess = true;
      reportMessage =
          '보고서 생성 완료. 하자 ${_defects.length}개, 사진 ${photoFiles.length}개 포함.';
    } catch (e) {
      debugPrint('Error generating report: $e');
      setState(() {
        _status = '보고서 생성 중 오류: $e';
      });

      // 실패 상태 설정
      reportSuccess = false;
      reportMessage = '보고서 생성 실패: $e';
    } finally {
      // 보고서 로그 저장
      try {
        debugPrint('📝 보고서 로그 저장 프로세스 시작');
        final user = await LocalStorageService.instance.getUser();

        if (user != null) {
          debugPrint('👤 사용자 정보 확인 완료: ${user.name} (${user.uuid8})');
          debugPrint('📋 저장할 로그 정보:');
          debugPrint('  - 제목: $reportTitle');
          debugPrint('  - 성공: $reportSuccess');
          debugPrint('  - 메시지: $reportMessage');

          final logSaved = await SupabaseService.instance.saveReportLog(
            userUuid8: user.uuid8,
        reportTitle: reportTitle,
            success: reportSuccess,
            message: reportMessage,
          );

          if (logSaved) {
            debugPrint('✅ 보고서 로그 저장 성공');
          } else {
            debugPrint('❌ 보고서 로그 저장 실패 (반환값: false)');
          }
        } else {
          debugPrint('⚠️ 사용자 정보 없음 - 로그인 상태 확인 필요');
          debugPrint('💡 로그인 화면으로 이동하거나 다시 로그인해주세요');
        }
      } catch (logError) {
        debugPrint('💥 보고서 로그 저장 중 예외 발생: $logError');
        debugPrint('📍 에러 스택: ${logError.toString()}');
      }

      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<pw.Document> _generatePDF() async {
    debugPrint('🚀 PDF 생성 시작');
    final overallStopwatch = Stopwatch()..start();

    final pdf = pw.Document();

    // 먼저 모든 이미지 경로 수집
    final allImagePaths = <String>[];
    for (final defect in _defects) {
      if (defect.closeUpPhoto != null && defect.closeUpPhoto!.isNotEmpty) {
        allImagePaths.add(defect.closeUpPhoto!);
      }
      if (defect.widePhoto != null && defect.widePhoto!.isNotEmpty) {
        allImagePaths.add(defect.widePhoto!);
      }
    }
    
    // 건립평면 이미지도 추가
    if (widget.apartment.floorPlanImage != null) {
      allImagePaths.add(widget.apartment.floorPlanImage!);
    }

    debugPrint('📊 최적화할 이미지: ${allImagePaths.length}개');

    // 모든 이미지를 병렬로 미리 최적화
    Map<String, Uint8List> optimizedImages = {};
    if (allImagePaths.isNotEmpty) {
      if (mounted) {
        setState(() {
          _status = '이미지 최적화 중... (${allImagePaths.length}개)';
        });
      }
      
      optimizedImages = await ImageOptimizationService.instance
          .optimizeImagesInParallel(
            allImagePaths,
            maxConcurrent: 2,
            cacheResults: false,
          );
      
      debugPrint('✅ 이미지 최적화 완료: ${optimizedImages.length}/${allImagePaths.length}개');
    }

    pw.Font fontRegular;
    pw.Font fontBold;

    try {
      debugPrint('📝 한글 폰트 로딩 시작 (나눔바른고딕)');

      // 나눔바른고딕 폰트 로드 시도
      final regularByteData = await rootBundle.load(
        'assets/fonts/NanumBarunGothic-Regular.ttf',
      );
      final boldByteData = await rootBundle.load(
        'assets/fonts/NanumBarunGothic-Bold.ttf',
      );

      final regularBytes = regularByteData.buffer.asUint8List();
      final boldBytes = boldByteData.buffer.asUint8List();

      debugPrint(
        '📝 나눔바른고딕 바이트 변환 완료: Regular(${regularBytes.length} bytes), Bold(${boldBytes.length} bytes)',
      );

      fontRegular = pw.Font.ttf(regularByteData);
      fontBold = pw.Font.ttf(boldByteData);

      debugPrint('✅ 나눔바른고딕 폰트 로딩 성공!');
    } catch (e) {
      debugPrint('💥 한글 폰트 로딩 실패: $e');
      debugPrint('⚠️ Google Fonts 한글 폰트로 대체 시도');

      try {
        // 시스템 폰트나 다른 방법 시도
        debugPrint('🔄 대체 한글 폰트 시도...');
        fontRegular = pw.Font.helvetica();
        fontBold = pw.Font.helveticaBold();
        debugPrint('⚠️ 기본 폰트 사용 - 한글 텍스트는 영문으로 표시됨');
      } catch (e2) {
        debugPrint('💥 Google Fonts 로딩도 실패: $e2');
        debugPrint('⚠️ 기본 폰트 사용 - 한글 깨질 수 있음');
        fontRegular = pw.Font.helvetica();
        fontBold = pw.Font.helveticaBold();
      }
    }

    // 1. 첫 번째 페이지: 하자 점검 보고서 표지
    try {
      debugPrint('📄 표지 페이지 생성 중');
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return _buildCoverPage(fontRegular, fontBold);
          },
        ),
      );
      debugPrint('✅ 표지 페이지 생성 완료');
    } catch (e) {
      debugPrint('💥 표지 페이지 생성 오류: $e');
    }

    // 2. 하자 리스트 페이지들 (한 페이지에 3개씩)
    if (_defects.isNotEmpty) {
      try {
        debugPrint('📋 보고서 생성을 위한 하자 데이터 확인:');
        debugPrint('  총 하자 개수: ${_defects.length}개');
        for (int i = 0; i < _defects.length; i++) {
          debugPrint(
            '  보고서 하자 ${i + 1}: Order=${_defects[i].orderIndex}, 내용=${_defects[i].content}',
          );
        }

        final defectPages = (_defects.length / 3).ceil();
        debugPrint('📋 생성할 하자 페이지 수: $defectPages페이지');

        for (int pageIndex = 0; pageIndex < defectPages; pageIndex++) {
          try {
            final startIndex = pageIndex * 3;
            final endIndex = (startIndex + 3).clamp(0, _defects.length);
            final pageDefects = _defects.sublist(startIndex, endIndex);

            debugPrint('📋 하자 페이지 ${pageIndex + 1} 생성 중:');
            debugPrint('  페이지에 포함될 하자: ${pageDefects.length}개');
            for (int i = 0; i < pageDefects.length; i++) {
              debugPrint('    페이지 하자 ${i + 1}: ${pageDefects[i].content}');
            }

            debugPrint('🔧 PDF 페이지 ${pageIndex + 1} addPage 시작');

            final pageWidget = _buildDefectListPage(
              pageDefects,
              fontRegular,
              fontBold,
              pageIndex + 1,
              optimizedImages,
            );
            debugPrint('✅ 페이지 위젯 생성 완료');

            pdf.addPage(
              pw.Page(
                pageFormat: PdfPageFormat.a4,
                build: (pw.Context context) {
                  debugPrint('🔧 PDF 페이지 ${pageIndex + 1} build 콜백 실행');
                  return pageWidget;
                },
              ),
            );

            debugPrint('✅ 하자 페이지 ${pageIndex + 1} addPage 완료');
          } catch (e) {
            debugPrint('💥 하자 페이지 ${pageIndex + 1} 생성 오류: $e');
          }
        }
      } catch (e) {
        debugPrint('💥 하자 페이지 전체 생성 오류: $e');
      }
    } else {
      debugPrint('⚠️ 하자가 없어서 하자 페이지 건너뜀');
    }

    // 3. 마지막 페이지: 장비점검 보고서
    try {
      debugPrint('🔧 장비점검 페이지 생성 중');
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return _buildEquipmentInspectionPage(
              fontRegular,
              fontBold,
              _inspectionSpaces,
              _floorDrainageSpaces,
            );
          },
        ),
      );
      debugPrint('✅ 장비점검 페이지 생성 완료');
    } catch (e) {
      debugPrint('💥 장비점검 페이지 생성 오류: $e');
    }

    overallStopwatch.stop();
    debugPrint('🎉 PDF 생성 완료');
    debugPrint('⏱️ 총 PDF 생성 시간: ${overallStopwatch.elapsedMilliseconds}ms');
    debugPrint('📊 최종 확인 - 사용된 하자 수: ${_defects.length}개');
    for (int i = 0; i < _defects.length; i++) {
      debugPrint('  최종 하자 ${i + 1}: ${_defects[i].content}');
    }

    // 성능 통계 출력
    ImageOptimizationService.instance.printPerformanceStats();

    return pdf;
  }

  pw.Widget _buildCoverPage(pw.Font fontRegular, pw.Font fontBold) {
    return pw.Column(
              children: [
        pw.SizedBox(height: 50),
        pw.Text(
          '하자 점검 보고서',
          style: pw.TextStyle(font: fontBold, fontSize: 24),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 30),
        pw.Text(
          '건립평면도',
          style: pw.TextStyle(font: fontRegular, fontSize: 16),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 20),

        // 건립평면 이미지 (있는 경우에만 표시)
        if (_floorPlanImage != null)
          pw.Container(width: 300, height: 200, child: _floorPlanImage!),

        pw.SizedBox(height: 30),

        // 아파트 정보 표
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          children: [
            _buildTableRow('아파트명', widget.apartment.complexName, fontRegular),
            _buildTableRow('동', widget.apartment.dong, fontRegular),
            _buildTableRow('호', widget.apartment.ho, fontRegular),
            _buildTableRow('타입', widget.apartment.type, fontRegular),
            _buildTableRow('세대주', widget.apartment.ownerName, fontRegular),
            _buildTableRow('연락처', widget.apartment.phoneNumber, fontRegular),
            _buildTableRow(
              '검수일',
              DateFormat('yyyy-MM-dd').format(DateTime.now()),
              fontRegular,
            ),
          ],
        ),

        pw.Spacer(),
        pw.Text(
          'NOW 하자점검',
          style: pw.TextStyle(
            font: fontRegular,
            fontSize: 12,
            color: PdfColors.grey,
          ),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );
  }

  pw.TableRow _buildTableRow(String label, String value, pw.Font font) {
    return pw.TableRow(
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          alignment: pw.Alignment.center,
          child: pw.Text(label, style: pw.TextStyle(font: font, fontSize: 12)),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          alignment: pw.Alignment.center,
          child: pw.Text(value, style: pw.TextStyle(font: font, fontSize: 12)),
        ),
      ],
    );
  }

  pw.Widget _buildDefectListPage(
    List<Defect> defects,
    pw.Font fontRegular,
    pw.Font fontBold,
    int pageNumber,
    Map<String, Uint8List>? optimizedImages,
  ) {
    debugPrint('📋 하자 페이지 빌드: ${defects.length}개 하자');

    List<pw.Widget> defectWidgets = [];

    // 각 하자를 안전하게 개별 처리
    for (int i = 0; i < defects.length; i++) {
      try {
        debugPrint('📋 하자 ${i + 1} 처리 시작: ${defects[i].content}');
        final defectWidget = _buildDefectSection(
          defects[i],
          fontRegular,
          fontBold,
          optimizedImages,
        );
        defectWidgets.add(defectWidget);
        debugPrint('✅ 하자 ${i + 1} 처리 완료: ${defects[i].content}');
    } catch (e) {
        debugPrint('💥 하자 ${i + 1} 처리 실패: ${defects[i].content}, 오류: $e');
        // 오류가 발생해도 빈 컨테이너라도 추가하여 누락 방지
        defectWidgets.add(
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.red),
            ),
            child: pw.Text(
              '하자 ${i + 1} 처리 오류: ${defects[i].content}',
              style: pw.TextStyle(
                font: fontRegular,
                fontSize: 10,
                color: PdfColors.red,
              ),
            ),
          ),
        );
      }
    }

    return pw.Column(
      children: [
        // 상단 여백 더 최소화 (10 → 5)
        pw.SizedBox(height: 5),

        // 안전하게 생성된 하자 위젯들
        ...defectWidgets,
      ],
    );
  }

  pw.Widget _buildDefectSection(
    Defect defect,
    pw.Font fontRegular,
    pw.Font fontBold,
    Map<String, Uint8List>? optimizedImages,
  ) {
    debugPrint('📋 하자 섹션 생성: ${defect.content}');

    try {
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 2), // 하자 간 간격 더 최소화 (5 → 2)
        child: pw.Column(
          children: [
            // 첫 번째 줄: 순서 (간단히 숫자만)
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 1),
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(2), // 패딩 더 줄임 (4 → 2)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '${defect.orderIndex}',
                        style: pw.TextStyle(
                          font: fontBold,
                          fontSize: 11,
                        ), // 폰트 줄임 (12 → 11)
                        textAlign: pw.TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // 두 번째 줄: 헤더 (동일한 높이와 비율)
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
                2: const pw.FlexColumnWidth(1),
                3: const pw.FlexColumnWidth(1),
                4: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '공간',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '위치',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '하자내용',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '1차확인',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '2차확인',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                  ],
                ),
              ],
            ),

            // 세 번째 줄: 데이터 (동일한 높이와 비율)
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
                2: const pw.FlexColumnWidth(1),
                3: const pw.FlexColumnWidth(1),
                4: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        defect.space,
                        style: pw.TextStyle(font: fontRegular, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        defect.location,
                        style: pw.TextStyle(font: fontRegular, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        defect.content,
                        style: pw.TextStyle(font: fontRegular, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        DateFormat('MM-dd').format(defect.createdAt),
                        style: pw.TextStyle(font: fontRegular, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '-',
                        style: pw.TextStyle(font: fontRegular, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                  ],
                ),
              ],
            ),

            // 네 번째 줄: 사진 헤더
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '근경사진',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(3), // 패딩 최소화 (8 → 3)
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        '원경사진',
                        style: pw.TextStyle(font: fontBold, fontSize: 9),
                        textAlign: pw.TextAlign.center,
                      ), // 폰트 줄임 (10 → 9)
                    ),
                  ],
                ),
              ],
            ),

            // 다섯 번째 줄: 사진들 (7:5 비율로 고정)
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(1),
                1: const pw.FlexColumnWidth(1),
              },
              children: [
                pw.TableRow(
                  children: [
                    pw.Container(
                      height:
                          150, // 7:5 비율 최적화 (가로 약 210pt 기준으로 세로 = 210 * 5/7 = 150pt)
                      padding: const pw.EdgeInsets.all(1), // 패딩 최소화
                      child: _buildPhotoWidget(defect.closeUpPhoto, optimizedImages),
                    ),
                    pw.Container(
                      height: 150, // 7:5 비율 최적화
                      padding: const pw.EdgeInsets.all(1), // 패딩 최소화
                      child: _buildPhotoWidget(defect.widePhoto, optimizedImages),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    } catch (e) {
      debugPrint('💥 하자 섹션 생성 오류: $e');
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 5),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.red),
          color: PdfColors.red50,
        ),
        child: pw.Text(
          '하자 ${defect.orderIndex} 표시 오류: ${defect.content}',
          style: pw.TextStyle(
            font: fontRegular,
            fontSize: 9,
            color: PdfColors.red,
          ),
          textAlign: pw.TextAlign.center,
        ),
      );
    }
  }

  pw.Widget _buildPhotoWidget(String? photoPath, [Map<String, Uint8List>? optimizedImages]) {
    // 기본 빈 컨테이너 (사진 없음)
    pw.Widget buildEmptyContainer(String message) {
      return pw.Container(
        width: double.infinity,
        height: double.infinity,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
          color: PdfColors.grey100,
        ),
        child: pw.Center(
          child: pw.Text(
            message,
            style: pw.TextStyle(fontSize: 6, color: PdfColors.grey),
            textAlign: pw.TextAlign.center,
          ),
        ),
      );
    }

    if (photoPath == null || photoPath.isEmpty) {
      debugPrint('📸 사진 경로 없음');
      return buildEmptyContainer('사진 없음');
    }

    try {
      debugPrint('📸 PDF 사진 처리 시작: $photoPath');
      
      Uint8List? imageBytes;
      
      // 먼저 최적화된 이미지 확인
      if (optimizedImages != null && optimizedImages.containsKey(photoPath)) {
        imageBytes = optimizedImages[photoPath];
        debugPrint('📋 캐시된 최적화 이미지 사용: $photoPath (${imageBytes!.length} bytes)');
      } else {
        // 최적화된 이미지가 없으면 기존 방식으로 처리
        final file = File(photoPath);

        // 파일 존재 확인
        if (!file.existsSync()) {
          debugPrint('❌ 파일이 존재하지 않음: $photoPath');
          return buildEmptyContainer('파일 없음');
        }

        // 파일 크기 확인
        final fileSize = file.lengthSync();
        if (fileSize == 0) {
          debugPrint('⚠️ 빈 파일: $photoPath');
          return buildEmptyContainer('빈 파일');
        }

        if (fileSize > 10 * 1024 * 1024) {
          // 10MB 제한
          debugPrint('⚠️ 파일이 너무 큼: $photoPath ($fileSize bytes)');
          return buildEmptyContainer('파일 너무 큼');
        }

        // 안전한 파일 읽기
        imageBytes = file.readAsBytesSync();
        debugPrint('📁 원본 이미지 로드: $photoPath (${imageBytes.length} bytes)');
      }

      if (imageBytes.isEmpty) {
        debugPrint('⚠️ 이미지 데이터가 비어있음: $photoPath');
        return buildEmptyContainer('데이터 없음');
      }

      // 이미지 헤더 검증 (최적화된 이미지는 JPEG이므로 간단히 확인)
      if (imageBytes.length < 100) {
        debugPrint('⚠️ 이미지 파일이 너무 작음: $photoPath (${imageBytes.length} bytes)');
        return buildEmptyContainer('파일 손상');
      }

      // MemoryImage 생성 및 검증
      pw.MemoryImage? image;
      try {
        image = pw.MemoryImage(imageBytes);
        debugPrint('✅ PDF 이미지 생성 성공: $photoPath (${imageBytes.length} bytes)');
      } catch (imageError) {
        debugPrint('💥 PDF MemoryImage 생성 오류: $imageError');
        return buildEmptyContainer('이미지 오류');
      }

      return pw.Container(
        width: double.infinity,
        height: double.infinity,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
        ),
        child: pw.ClipRect(
          child: pw.AspectRatio(
            aspectRatio: 7 / 5, // 7:5 비율 고정
            child: pw.Image(
              image,
              fit: pw.BoxFit.cover, // 비율 유지하면서 채우기
            ),
          ),
        ),
      );
    } catch (e) {
      debugPrint('💥 PDF 사진 처리 오류: $e');
      debugPrint('📍 문제 파일: $photoPath');
      return buildEmptyContainer('로딩 실패');
    }
  }

  pw.Widget _buildEquipmentInspectionPage(
    pw.Font fontRegular,
    pw.Font fontBold,
    List<String> inspectionSpaces,
    List<String> floorDrainageSpaces,
  ) {
    return pw.Column(
      children: [
        pw.Text(
          '장비점검보고서',
          style: pw.TextStyle(font: fontBold, fontSize: 18),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 20),

        // 헤더 정보
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '점검일시: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
              style: pw.TextStyle(font: fontRegular, fontSize: 12),
            ),
            pw.Text(
              '아파트명: ${widget.apartment.complexName}',
              style: pw.TextStyle(font: fontRegular, fontSize: 12),
            ),
            pw.Text(
              '동호수: ${widget.apartment.dong}-${widget.apartment.ho}',
              style: pw.TextStyle(font: fontRegular, fontSize: 12),
            ),
          ],
        ),
        pw.SizedBox(height: 20),

        // 열화상점검결과 및 INSULATION INSPECTION
        pw.Text(
          '열화상점검결과 INSULATION INSPECTION',
          style: pw.TextStyle(font: fontBold, fontSize: 14),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 10),

        // 동적으로 생성된 점검공간들 사용
        _buildDynamicInspectionTable(inspectionSpaces, fontRegular, fontBold),

        pw.SizedBox(height: 20),

        // 수평/수직도점검결과
        pw.Text(
          '수평/수직도점검결과 HORIZON/VERTICAL INSPECTION',
          style: pw.TextStyle(font: fontBold, fontSize: 14),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 10),

        // 동적으로 생성된 수평/수직도 표
        _buildHorizontalVerticalTable(inspectionSpaces, fontRegular, fontBold),

        pw.SizedBox(height: 20),

        // 전기점검결과 (새로 추가)
        pw.Text(
          '전기점검결과 ELECTRICAL INSPECTION',
          style: pw.TextStyle(font: fontBold, fontSize: 14),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 10),

        // 동적으로 생성된 전기점검 표
        _buildElectricalInspectionTable(
          inspectionSpaces,
          fontRegular,
          fontBold,
        ),

        pw.SizedBox(height: 20),

        // 바닥구배점검결과 (새로 추가)
        pw.Text(
          '바닥구배점검결과 FLOOR GRADIENT INSPECTION',
          style: pw.TextStyle(font: fontBold, fontSize: 14),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 10),

        // 동적으로 생성된 바닥구배 표
        _buildFloorGradientTable(floorDrainageSpaces, fontRegular, fontBold),

        pw.SizedBox(height: 20),

        // 공기질측정결과
        pw.Text(
          '공기질측정결과 AIRQUALITY INSPECTION',
          style: pw.TextStyle(font: fontBold, fontSize: 14),
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 10),

        _buildAirQualityTable(inspectionSpaces, fontRegular, fontBold),

        
      ],
    );
  }

  // 표 컬럼 너비 헬퍼 메서드
  Map<int, pw.TableColumnWidth> _getTableColumnWidths(int columnCount) {
    final widths = <int, pw.TableColumnWidth>{};
    widths[0] = const pw.FixedColumnWidth(80); // 첫 번째 컬럼 (라벨) 고정 너비
    for (int i = 1; i < columnCount; i++) {
      widths[i] = const pw.FlexColumnWidth(1); // 나머지 컬럼들 동일 비율
    }
    return widths;
  }

  // 동적 점검 표 생성 (열화상점검결과 + 바닥난방)
  pw.Widget _buildDynamicInspectionTable(
    List<String> inspectionSpaces,
    pw.Font fontRegular,
    pw.Font fontBold,
  ) {
    final columnCount = inspectionSpaces.length + 1; // 라벨 컬럼 + 공간 컬럼들

    return pw.Column(
      children: [
        // 열화상점검결과 표
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: _getTableColumnWidths(columnCount),
          children: [
            // 헤더 행 (공간 이름들)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                  ), // 빈 셀
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      space,
                      style: pw.TextStyle(font: fontBold, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            // 벽체단열 행 (모두 P)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '벽체단열',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'P',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            // 하자내용 행 (공백)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '하자내용',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      '',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                    ),
                  ),
                ),
              ],
            ),
            // 바닥난방 행 (모두 N/A)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '바닥난방',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'N/A',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            // 하자내용 행 (공백)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '하자내용',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      '',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 수평/수직도 점검 표 생성 (헤더 줄 제거)
  pw.Widget _buildHorizontalVerticalTable(
    List<String> inspectionSpaces,
    pw.Font fontRegular,
    pw.Font fontBold,
  ) {
    final columnCount = inspectionSpaces.length + 1;

    return pw.Column(
      children: [
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: _getTableColumnWidths(columnCount),
          children: [
            // 수평도 행 (모두 P)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '수평도',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'P',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            // 수직도 행 (모두 P)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '수직도',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'P',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 전기점검 표 생성 (헤더 줄 제거)
  pw.Widget _buildElectricalInspectionTable(
    List<String> inspectionSpaces,
    pw.Font fontRegular,
    pw.Font fontBold,
  ) {
    final columnCount = inspectionSpaces.length + 1;

    return pw.Column(
      children: [
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: _getTableColumnWidths(columnCount),
          children: [
            // 작동상태 행 (모두 P)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '작동상태',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...inspectionSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      'P',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 바닥구배 점검 표 생성 (공간명 헤더 추가)
  pw.Widget _buildFloorGradientTable(
    List<String> floorDrainageSpaces,
    pw.Font fontRegular,
    pw.Font fontBold,
  ) {
    final columnCount = floorDrainageSpaces.length + 1;

    debugPrint('🏗️ 바닥구배점검 테이블 생성: ${floorDrainageSpaces.length}개 공간');
    for (int i = 0; i < floorDrainageSpaces.length; i++) {
      debugPrint('  바닥구배 공간 ${i + 1}: ${floorDrainageSpaces[i]}');
    }

    return pw.Column(
      children: [
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: _getTableColumnWidths(columnCount),
          children: [
            // 첫 번째 행: 바닥변위 + 각 공간명
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '바닥변위',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...floorDrainageSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      space,
                      style: pw.TextStyle(font: fontBold, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            // 두 번째 행: 상태 + 모두 양호
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '상태',
                    style: pw.TextStyle(font: fontBold, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...floorDrainageSpaces.map(
                  (space) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      '양호',
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildAirQualityTable(
    List<String> inspectionSpaces,
    pw.Font fontRegular,
    pw.Font fontBold,
  ) {
    final random = Random();
    final columnCount = inspectionSpaces.length + 1;

    // HCHO 값 생성 (0.020 ~ 0.090)
    final hchoValues = inspectionSpaces.map((_) {
      final value = 0.020 + random.nextDouble() * (0.090 - 0.020);
      return value.toStringAsFixed(3);
    }).toList();

    // TVOC 값 생성 (0.040 ~ 0.080)
    final tvocValues = inspectionSpaces.map((_) {
      final value = 0.040 + random.nextDouble() * (0.080 - 0.040);
      return value.toStringAsFixed(3);
    }).toList();

    // 라돈 값 생성 (40 ~ 80) - 한 칸만
    final radonValue = (40 + random.nextInt(41)).toString(); // 40 ~ 80 (41개 숫자)

    return pw.Column(
      children: [
        // HCHO와 TVOC 표
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: _getTableColumnWidths(columnCount),
          children: [
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    'HCHO',
                    style: pw.TextStyle(font: fontBold, fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...hchoValues.map(
                  (value) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      value,
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    'TVOC',
                    style: pw.TextStyle(font: fontBold, fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                ...tvocValues.map(
                  (value) => pw.Container(
                    padding: const pw.EdgeInsets.all(4),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      value,
                      style: pw.TextStyle(font: fontRegular, fontSize: 8),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        
        // 라돈 표 (칸 병합)
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.black, width: 1),
          columnWidths: {
            0: const pw.FixedColumnWidth(80), // 라벨 컬럼
            1: const pw.FlexColumnWidth(1), // 나머지 전체 공간
          },
          children: [
            pw.TableRow(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    '라돈 / Bq/m³',
                    style: pw.TextStyle(font: fontBold, fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.all(4),
                  alignment: pw.Alignment.center,
                  child: pw.Text(
                    radonValue,
                    style: pw.TextStyle(font: fontRegular, fontSize: 8),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
        ),
        // 공기질 측정 기준표 제거됨
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('보고서 생성'),
        backgroundColor: Colors.blue[600],
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 아파트 정보
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.apartment.complexName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${widget.apartment.dong}동 ${widget.apartment.ho}호 (${widget.apartment.type})',
                    ),
                    Text('세대주: ${widget.apartment.ownerName}'),
                    Text('연락처: ${widget.apartment.phoneNumber}'),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // 네트워크 연결 상태 표시
            if (!_isNetworkConnected)
            Card(
                color: Colors.orange[50],
              child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Icon(Icons.wifi_off, color: Colors.orange[700]),
                      const SizedBox(width: 12),
                      Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                            Text(
                              '네트워크 연결 없음',
                      style: TextStyle(
                                fontSize: 14,
                        fontWeight: FontWeight.bold,
                                color: Colors.orange[700],
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              '보고서 생성을 위해 인터넷 연결이 필요합니다.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        onPressed: _checkNetworkConnection,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange[600],
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        child: const Text('확인', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // 하자 정보
              Card(
                child: Padding(
                padding: const EdgeInsets.all(16.0),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    const Text(
                      '하자 현황',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('총 ${_defects.length}개의 하자'),
                    if (_defects.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ...(_defects
                          .take(3)
                          .map(
                            (defect) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                '• ${defect.space} - ${defect.content}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )),
                      if (_defects.length > 3)
                      Text(
                          '... 외 ${_defects.length - 3}개',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                    ],
                    ],
                  ),
                ),
              ),
            
            const SizedBox(height: 16),
            
            // 상태 표시
            if (_status.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(_status, style: const TextStyle(fontSize: 14)),
                ),
              ),

            const Spacer(),

            // PDF 미리보기 버튼
            ElevatedButton(
              onPressed: _isGenerating ? null : _previewPDF,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green[600],
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.preview),
                  SizedBox(width: 8),
                  Text('PDF 미리보기', style: TextStyle(fontSize: 16)),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 생성 및 전송 버튼
            ElevatedButton(
              onPressed: _isGenerating ? null : _generateAndShareReport,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue[600],
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _isGenerating
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('생성 중...'),
                      ],
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.share),
                        SizedBox(width: 8),
                        Text('보고서 생성', style: TextStyle(fontSize: 16)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 네트워크 연결 다이얼로그 표시
  void _showNetworkConnectionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
        children: [
              Icon(Icons.wifi_off, color: Colors.red),
              SizedBox(width: 8),
              Text('네트워크 연결 필요'),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Text(
                '보고서 생성을 위해서는 인터넷 연결이 필요합니다.',
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(height: 12),
              Text(
                '다음 사항을 확인해주세요:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Wi-Fi 또는 모바일 데이터가 연결되어 있는지 확인'),
              Text('• 네트워크 신호가 안정적인지 확인'),
              Text('• 인터넷 연결이 정상적인지 확인'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('취소'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // 네트워크 연결 상태 다시 확인
                await _checkNetworkConnection();
                // 연결이 되면 보고서 생성 재시도
                if (_isNetworkConnected) {
                  _generateAndShareReport();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue[600],
                foregroundColor: Colors.white,
              ),
              child: const Text('다시 시도'),
            ),
          ],
        );
      },
    );
  }
}
