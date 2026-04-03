// ignore_for_file: sort_constructors_first

import 'dart:io';

class DownloadHistoryItem {
  final String id;
  final String title;
  final String url;
  final String? webpageUrl;
  final String filePath;
  final String? thumbnailPath;
  final DateTime date;
  final String format;
  final String status; // 'analyzed', 'downloading', 'completed', 'failed', 'canceled'
  final double? fileSizeMb;
  final String? errorMessage;
  final bool isAudio;
  final double progress; // 0.0 to 1.0

  DownloadHistoryItem({
    required this.id,
    required this.title,
    required this.url,
    this.webpageUrl,
    required this.filePath,
    this.thumbnailPath,
    required this.date,
    required this.format,
    required this.status,
    this.fileSizeMb,
    this.errorMessage,
    this.isAudio = false,
    this.progress = 0.0,
  });

  factory DownloadHistoryItem.fromJson(Map<String, dynamic> json) {
    return DownloadHistoryItem(
      id: json['id'] as String,
      title: json['title'] as String,
      url: json['url'] as String,
      webpageUrl: json['webpageUrl'] as String?,
      filePath: json['filePath'] as String,
      thumbnailPath: json['thumbnailPath'] as String?,
      date: DateTime.parse(json['date'] as String),
      format: json['format'] as String,
      status: json['status'] as String,
      fileSizeMb: (json['fileSizeMb'] as num?)?.toDouble(),
      errorMessage: json['errorMessage'] as String?,
      isAudio: json['isAudio'] as bool? ?? false,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'url': url,
      'webpageUrl': webpageUrl,
      'filePath': filePath,
      'thumbnailPath': thumbnailPath,
      'date': date.toIso8601String(),
      'format': format,
      'status': status,
      'fileSizeMb': fileSizeMb,
      'errorMessage': errorMessage,
      'isAudio': isAudio,
      'progress': progress,
    };
  }

  bool get fileExists => filePath.isNotEmpty && File(filePath).existsSync();

  bool get isDownloading => status == 'downloading';
  bool get isCompleted => status == 'completed' || status == 'Terminé';
  bool get isAnalyzed => status == 'analyzed';
  bool get isFailed => status == 'failed' || status == 'Erreur';
  bool get isCanceled => status == 'canceled' || status == 'Annulé';

  String get formattedSize {
    if (fileSizeMb == null) return "—";
    if (fileSizeMb! < 1) return "${(fileSizeMb! * 1024).toStringAsFixed(1)} Ko";
    if (fileSizeMb! > 1024) return "${(fileSizeMb! / 1024).toStringAsFixed(1)} Go";
    return "${fileSizeMb!.toStringAsFixed(1)} Mo";
  }

  DownloadHistoryItem copyWith({
    String? status,
    double? progress,
    String? filePath,
    double? fileSizeMb,
    String? errorMessage,
    String? thumbnailPath,
  }) {
    return DownloadHistoryItem(
      id: id,
      title: title,
      url: url,
      webpageUrl: webpageUrl,
      filePath: filePath ?? this.filePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      date: date,
      format: format,
      status: status ?? this.status,
      fileSizeMb: fileSizeMb ?? this.fileSizeMb,
      errorMessage: errorMessage ?? this.errorMessage,
      isAudio: isAudio,
      progress: progress ?? this.progress,
    );
  }
}
