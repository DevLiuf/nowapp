import 'dart:io';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class NetworkService {
  static NetworkService? _instance;
  static NetworkService get instance => _instance ??= NetworkService._();
  
  NetworkService._();

  // 네트워크 연결 상태 확인
  Future<bool> isConnected() async {
    try {
      // 1. connectivity_plus로 기본 연결 상태 확인
      final connectivityResult = await Connectivity().checkConnectivity();
      
      if (connectivityResult == ConnectivityResult.none) {
        debugPrint('🌐 네트워크 연결 없음 (connectivity_plus)');
        return false;
      }

      // 2. 실제 인터넷 연결 확인 (DNS 조회)
      try {
        final result = await InternetAddress.lookup('google.com');
        if (result.isNotEmpty && result[0].rawAddress.isNotEmpty) {
          debugPrint('✅ 인터넷 연결 확인됨');
          return true;
        }
      } on SocketException catch (_) {
        debugPrint('❌ 인터넷 연결 실패 (DNS 조회 실패)');
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('❌ 네트워크 상태 확인 중 오류: $e');
      return false;
    }
  }

  // 네트워크 연결 상태 스트림
  Stream<bool> get connectionStream {
    return Connectivity().onConnectivityChanged.map((result) {
      final isConnected = result != ConnectivityResult.none;
      debugPrint('🌐 네트워크 상태 변경: ${isConnected ? "연결됨" : "연결 안됨"}');
      return isConnected;
    });
  }

  // 네트워크 연결 상태를 실시간으로 확인하는 스트림
  Stream<bool> get internetConnectionStream {
    return Stream.periodic(const Duration(seconds: 5), (_) async {
      return await isConnected();
    }).asyncMap((future) => future);
  }
}



