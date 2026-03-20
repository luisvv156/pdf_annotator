import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

class AppConstants {
  static const String appName = 'PDF Annotator Pro';
  static const String appVersion = '1.0.0';

  static const List<Color> highlightColors = [
    Color(0xFFFFF9C4),
    Color(0xFFC8E6C9),
    Color(0xFFBBDEFB),
    Color(0xFFFFCDD2),
    Color(0xFFE1BEE7),
    Color(0xFFFFE0B2),
    Color(0xFFD1C4E9),
    Color(0xFFB2EBF2),
  ];

  static const String viewModeList = 'list';
  static const String viewModeGrid = 'grid';

  static const String prefViewMode = 'view_mode';
  static const String prefThemeMode = 'theme_mode';
  static const String prefLastScanPath = 'last_scan_path';
  static const String prefReaderTipsShown = 'reader_tips_shown';

  static List<String> get defaultScanPaths {
    final home = Platform.environment['HOME'] ?? '';
    return [
      '/storage/emulated/0/Download',
      '/storage/emulated/0/Documents',
      '/storage/emulated/0/Books',
      '$home/Downloads',
      '$home/Documents',
    ];
  }
}
