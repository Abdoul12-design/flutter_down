class VideoFormat {
  final String formatId;
  final String? extension;
  final String? resolution;
  final String? note;
  final double? fileSize; // in bytes
  final String? vcodec;
  final String? acodec;

  VideoFormat({
    required this.formatId,
    this.extension,
    this.resolution,
    this.note,
    this.fileSize,
    this.vcodec,
    this.acodec,
  });

  factory VideoFormat.fromJson(Map<String, dynamic> json) {
    return VideoFormat(
      formatId: json['format_id'] as String,
      extension: json['ext'] as String?,
      resolution: json['resolution'] as String? ?? 
                  (json['width'] != null && json['height'] != null 
                      ? "${json['width']}x${json['height']}" 
                      : null),
      note: json['format_note'] as String?,
      fileSize: (json['filesize'] as num?)?.toDouble() ?? 
                (json['filesize_approx'] as num?)?.toDouble(),
      vcodec: json['vcodec'] as String?,
      acodec: json['acodec'] as String?,
    );
  }

  String get formattedSize {
    if (fileSize == null) return "~";
    if (fileSize! < 1024 * 1024) return "${(fileSize! / 1024).toStringAsFixed(1)} Ko";
    if (fileSize! > 1024 * 1024 * 1024) return "${(fileSize! / (1024 * 1024 * 1024)).toStringAsFixed(2)} Go";
    return "${(fileSize! / (1024 * 1024)).toStringAsFixed(1)} Mo";
  }

  Map<String, dynamic> toJson() {
    return {
      'format_id': formatId,
      'ext': extension,
      'resolution': resolution,
      'format_note': note,
      'filesize': fileSize,
      'vcodec': vcodec,
      'acodec': acodec,
    };
  }

  @override
  String toString() {
    return '$formatId ($extension) - $resolution - $formattedSize';
  }
}
