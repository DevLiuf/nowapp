import 'dart:io';
import 'package:crypto/crypto.dart';

class PhotoMetadata {
  final String id;
  final String originalPath;
  final String? galleryPath;
  final String fileName;
  final String fileHash;
  final DateTime createdAt;
  final DateTime? lastModified;
  final int fileSize;
  final String source; // 'camera' 또는 'gallery'
  final bool isRestored;
  final String? backupPath;

  PhotoMetadata({
    required this.id,
    required this.originalPath,
    this.galleryPath,
    required this.fileName,
    required this.fileHash,
    required this.createdAt,
    this.lastModified,
    required this.fileSize,
    required this.source,
    this.isRestored = false,
    this.backupPath,
  });

  // 파일로부터 해시값 생성
  static Future<String> generateFileHash(String filePath) async {
    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final digest = sha256.convert(bytes);
      return digest.toString();
    } catch (e) {
      return '';
    }
  }

  // 파일로부터 PhotoMetadata 생성
  static Future<PhotoMetadata> fromFile(
    String filePath, 
    String source, {
    String? galleryPath,
    String? backupPath,
  }) async {
    final file = File(filePath);
    final fileName = filePath.split('/').last;
    final fileStats = await file.stat();
    final fileHash = await generateFileHash(filePath);
    
    return PhotoMetadata(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      originalPath: filePath,
      galleryPath: galleryPath,
      fileName: fileName,
      fileHash: fileHash,
      createdAt: fileStats.accessed,
      lastModified: fileStats.modified,
      fileSize: fileStats.size,
      source: source,
      backupPath: backupPath,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'originalPath': originalPath,
      'galleryPath': galleryPath,
      'fileName': fileName,
      'fileHash': fileHash,
      'createdAt': createdAt.toIso8601String(),
      'lastModified': lastModified?.toIso8601String(),
      'fileSize': fileSize,
      'source': source,
      'isRestored': isRestored,
      'backupPath': backupPath,
    };
  }

  factory PhotoMetadata.fromJson(Map<String, dynamic> json) {
    return PhotoMetadata(
      id: json['id'],
      originalPath: json['originalPath'],
      galleryPath: json['galleryPath'],
      fileName: json['fileName'],
      fileHash: json['fileHash'],
      createdAt: DateTime.parse(json['createdAt']),
      lastModified: json['lastModified'] != null 
          ? DateTime.parse(json['lastModified'])
          : null,
      fileSize: json['fileSize'],
      source: json['source'],
      isRestored: json['isRestored'] ?? false,
      backupPath: json['backupPath'],
    );
  }

  PhotoMetadata copyWith({
    String? id,
    String? originalPath,
    String? galleryPath,
    String? fileName,
    String? fileHash,
    DateTime? createdAt,
    DateTime? lastModified,
    int? fileSize,
    String? source,
    bool? isRestored,
    String? backupPath,
  }) {
    return PhotoMetadata(
      id: id ?? this.id,
      originalPath: originalPath ?? this.originalPath,
      galleryPath: galleryPath ?? this.galleryPath,
      fileName: fileName ?? this.fileName,
      fileHash: fileHash ?? this.fileHash,
      createdAt: createdAt ?? this.createdAt,
      lastModified: lastModified ?? this.lastModified,
      fileSize: fileSize ?? this.fileSize,
      source: source ?? this.source,
      isRestored: isRestored ?? this.isRestored,
      backupPath: backupPath ?? this.backupPath,
    );
  }

  // 파일이 현재 존재하는지 확인
  Future<bool> exists() async {
    return await File(originalPath).exists();
  }

  // 갤러리 경로의 파일이 존재하는지 확인
  Future<bool> galleryExists() async {
    if (galleryPath == null) return false;
    return await File(galleryPath!).exists();
  }

  @override
  String toString() {
    return 'PhotoMetadata(fileName: $fileName, source: $source, exists: ${File(originalPath).existsSync()})';
  }
} 