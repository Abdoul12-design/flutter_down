// ignore_for_file: sort_constructors_first

// lib/models/video_item.dart
import 'package:flutter/foundation.dart';
import 'video_format.dart';

class VideoItem {
  /// Titre de la vidéo
  final String? title;

  /// URL directe de la vidéo (souvent un lien CDN ou manifeste)
  final String? url;

  /// URL de la page web (pour conserver les métadonnées lors du téléchargement)
  final String? webpageUrl;

  /// Durée au format texte
  final String? duration;

  /// URL de la miniature en ligne
  final String? thumbnail;

  /// Chemin local de la miniature téléchargée
  String? localThumbnailPath;

  /// Titre de la playlist
  final String? playlistTitle;

  /// Index dans la playlist
  final int? playlistIndex;

  /// Formats disponibles (peuplé lors de l'analyse)
  List<VideoFormat> availableFormats = [];

  /// ID du format sélectionné manuellement (null = auto/défaut)
  String? selectedFormatId;


  /// Progression du téléchargement (0.0 → 1.0)
  double _progress = 0.0;
  final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);

  double get progress => _progress;
  set progress(double value) {
    _progress = value;
    progressNotifier.value = value;
  }

  /// Statut actuel
  String status = "En attente";

  /// Indique si cette vidéo est en cours de téléchargement
  bool isDownloading = false;

  /// Message d'erreur
  String? errorMessage;

  /// ID dans l'historique
  String? historyId;

  /// Heure programmée pour le téléchargement
  DateTime? scheduledTime;

  /// Vitesse de téléchargement actuelle
  String? speed;

  /// Temps restant estimé
  String? eta;

  VideoItem({
    this.title,
    this.url,
    this.webpageUrl,
    this.duration,
    this.thumbnail,
    this.localThumbnailPath,
    this.playlistTitle,
    this.playlistIndex,
    this.availableFormats = const [],
    this.selectedFormatId,
    this.scheduledTime,
    this.speed,
    this.eta,
  });

    factory VideoItem.fromJson(Map<String, dynamic> json) {
    final item = VideoItem(
      title: json['title'] as String?,
      url: json['url'] as String?,
      webpageUrl: json['webpageUrl'] as String? ?? json['webpage_url'] as String?,
      duration: json['duration'] as String? ?? json['duration_string'] as String?,
      thumbnail: json['thumbnail'] as String? ?? json['thumbnails']?[0]?['url'] as String?,
      localThumbnailPath: json['localThumbnailPath'] as String?,
      playlistTitle: json['playlistTitle'] as String? ?? json['playlist_title'] as String?,
      playlistIndex: json['playlistIndex'] as int? ?? json['playlist_index'] as int?,
      selectedFormatId: json['selectedFormatId'] as String?,
      scheduledTime: json['scheduledTime'] != null ? DateTime.parse(json['scheduledTime']) : null,
      speed: json['speed'] as String?,
      eta: json['eta'] as String?,
    );

    item.historyId = json['historyId'] as String?;
    item.status = json['status'] as String? ?? "En attente";
    item.progress = (json['progress'] as num?)?.toDouble() ?? 0.0;
    item.isDownloading = json['isDownloading'] as bool? ?? false;
    item.errorMessage = json['errorMessage'] as String?;

    // Parse formats if available
    if (json['formats'] != null) {
      final formatsList = json['formats'] as List;
      item.availableFormats = formatsList
          .map((f) => VideoFormat.fromJson(f as Map<String, dynamic>))
          .toList();
    }

    return item;
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'url': url,
      'webpageUrl': webpageUrl,
      'duration': duration,
      'thumbnail': thumbnail,
      'localThumbnailPath': localThumbnailPath,
      'progress': progress,
      'status': status,
      'isDownloading': isDownloading,
      'errorMessage': errorMessage,
      'playlistTitle': playlistTitle,
      'playlistIndex': playlistIndex,
      'historyId': historyId,
      'duration_string': duration,
      'thumbnails': thumbnail != null ? [{'url': thumbnail}] : [],
      'formats': availableFormats.map((f) => f.toJson()).toList(),
      'selectedFormatId': selectedFormatId,
      'scheduledTime': scheduledTime?.toIso8601String(),
      'speed': speed,
      'eta': eta,
    };
  }

  /// Méthodes utilitaires
  bool get hasError => status == "Erreur";
  bool get isCompleted => status == "Terminé";
  bool get isActive => isDownloading && status == "En cours";

  @override
  String toString() {
    return 'VideoItem(title: $title, status: $status, progress: ${(progress * 100).toStringAsFixed(1)}%)';
  }
}
