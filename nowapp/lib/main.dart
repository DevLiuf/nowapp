import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/login_screen.dart';
import 'screens/apartment_list_screen.dart';
import 'services/supabase_service.dart';
import 'services/local_storage_service.dart';
import 'services/sync_service.dart';
import 'services/camera_service.dart';
import 'services/auto_photo_restoration_service.dart';
import 'services/image_optimization_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 세로 모드로 고정
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // Supabase 초기화
  await SupabaseService.initialize(
    url: 'https://jxgclgvmqumsplcdxwaj.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imp4Z2NsZ3ZtcXVtc3BsY2R4d2FqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDg2NzI1NDksImV4cCI6MjA2NDI0ODU0OX0.cwyHrtEWzfzaSwZLpqvuc52fccYXeZKdhPjD-GXzQ2g',
  );

  // 동기화 서비스 초기화
  await SyncService.instance.initialize();

  // 사진 무결성 검사 (백그라운드에서 실행)
  Future.delayed(const Duration(seconds: 2), () {
    CameraService.instance.scanAndCleanupPhotos();
  });

  runApp(const NOWApp());
}

class NOWApp extends StatelessWidget {
  const NOWApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NOWAPP',
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ko', 'KR'),
        Locale('en', 'US'),
      ],
      locale: const Locale('ko', 'KR'),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        fontFamily: 'NanumGothic',
        
        // AppBar 테마
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF2563EB),
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
          scrolledUnderElevation: 2,
          surfaceTintColor: Colors.transparent,
        ),
        
        // 버튼 테마
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            elevation: 2,
            shadowColor: const Color(0xFF2563EB).withValues(alpha: 0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        
        // 카드 테마
        cardTheme: CardThemeData(
          elevation: 4,
          shadowColor: Colors.black.withValues(alpha: 0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        
        // 입력 필드 테마
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.grey[50],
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
            borderSide: const BorderSide(color: Color(0xFF2563EB), width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.red[300]!),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        
        // 플로팅 액션 버튼 테마
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Color(0xFF2563EB),
          foregroundColor: Colors.white,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    // 짧은 스플래시 화면 표시
    await Future.delayed(const Duration(seconds: 2));
    
    // 이미지 캐시 정리 (메모리 절약)
    ImageOptimizationService.instance.clearCache();
    
    // 사진 자동 복원 시작
    AutoPhotoRestorationService.instance.performStartupRestoration();
    
    final isLoggedIn = await LocalStorageService.instance.isLoggedIn();
    final user = await LocalStorageService.instance.getUser();
    
    // 로그인 상태 디버그 정보
    print('🔍 === 로그인 상태 확인 ===');
    print('📱 로그인됨: $isLoggedIn');
    if (user != null) {
      print('👤 사용자 정보: ${user.name} (${user.uuid8})');
      print('🆔 사용자 ID: ${user.id}');
    } else {
      print('❌ 저장된 사용자 정보 없음');
    }
    print('🔍 ========================');
    
    if (mounted) {
      if (isLoggedIn && user != null) {
        print('➡️  아파트 목록 화면으로 이동');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const ApartmentListScreen()),
        );
      } else {
        print('➡️  로그인 화면으로 이동');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2563EB),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF2563EB),
              const Color(0xFF1D4ED8),
              const Color(0xFF1E40AF),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
                // 로고 컨테이너
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.home_work_rounded,
                    size: 60,
              color: Colors.white,
            ),
                ),
                const SizedBox(height: 32),
                const Text(
              'NOWAPP',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                    letterSpacing: 2,
              ),
            ),
                const SizedBox(height: 8),
            Text(
                  '하자 점검 보고서 시스템',
              style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w300,
              ),
            ),
                const SizedBox(height: 60),
                // 로딩 인디케이터
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }
}
