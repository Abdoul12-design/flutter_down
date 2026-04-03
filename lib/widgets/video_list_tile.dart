import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../models/video_item.dart';

class VideoListTile extends StatefulWidget {
  const VideoListTile({
    super.key,
    required this.video,
    required this.selected,
    required this.onChanged,
    this.onSelectFormat,
    this.onDelete,
    this.onCopy,
    this.onPause,
    this.onResume,
  });

  final VideoItem video;
  final bool selected;
  final ValueChanged<bool?> onChanged;
  final VoidCallback? onSelectFormat;
  final VoidCallback? onDelete;
  final VoidCallback? onCopy;
  final VoidCallback? onPause;
  final VoidCallback? onResume;

  @override
  State<VideoListTile> createState() => _VideoListTileState();
}

class _VideoListTileState extends State<VideoListTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final video = widget.video;
    
    final hasLocalThumbnail = video.localThumbnailPath != null &&
        File(video.localThumbnailPath!).existsSync();

    // Déterminer l'icône et la couleur en fonction du statut
    final (IconData icon, Color color) = _getStatusIconAndColor(video, theme);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: _isHovered 
            ? [BoxShadow(color: theme.shadowColor.withValues(alpha: 0.1), blurRadius: 8, offset: const Offset(0, 4))] 
            : [],
        ),
        child: Card(
          margin: EdgeInsets.zero,
          elevation: _isHovered ? 4 : 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _isHovered ? theme.colorScheme.primary.withValues(alpha: 0.3) : Colors.transparent,
              width: 1,
            ),
          ),
          child: Column(
            children: [
              // Ligne principale (checkbox + miniature + infos + actions)
              Stack(
                children: [
                  CheckboxListTile(
                    value: widget.selected,
                    onChanged: widget.onChanged,
                    controlAffinity: ListTileControlAffinity.leading,
                    secondary: SizedBox(
                      width: 100,
                      height: 56,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: hasLocalThumbnail
                            ? Image.file(
                                File(video.localThumbnailPath!),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _fallbackThumbnail(),
                              )
                            : (video.thumbnail != null
                                ? CachedNetworkImage(
                                    imageUrl: video.thumbnail!,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 200,
                                    placeholder: (context, url) => Shimmer.fromColors(
                                      baseColor: Colors.grey[900]!,
                                      highlightColor: Colors.grey[800]!,
                                      child: Container(color: Colors.grey[900]),
                                    ),
                                    errorWidget: (context, url, error) => _fallbackThumbnail(),
                                  )
                                : _fallbackThumbnail()),
                      ),
                    ),
                    title: Padding(
                      padding: const EdgeInsets.only(right: 64),
                      child: Text(
                        video.title ?? "Titre inconnu",
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (video.playlistTitle != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              "Playlist: ${video.playlistTitle} #${video.playlistIndex}",
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        Text(
                          video.duration ?? "Durée inconnue",
                          style: TextStyle(color: Colors.grey[400], fontSize: 13),
                        ),
                      ],
                    ),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  
                  // Actions rapides (Copier, Supprimer)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.onCopy != null)
                          IconButton(
                            icon: const Icon(Icons.copy, size: 18),
                            onPressed: widget.onCopy,
                            tooltip: 'Copier l\'URL',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            visualDensity: VisualDensity.compact,
                            color: Colors.grey[400],
                          ),
                        if (widget.onDelete != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: widget.onDelete,
                              tooltip: 'Supprimer',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              visualDensity: VisualDensity.compact,
                              color: Colors.redAccent.withValues(alpha: 0.7),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),

              // Barre de progression + statut (si en cours ou terminé/échoué)
              ValueListenableBuilder<double>(
                valueListenable: video.progressNotifier,
                builder: (context, progress, child) {
                  if (progress <= 0 && !video.hasError && !video.isCompleted) {
                    return const SizedBox.shrink();
                  }
                  
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Barre de progression
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: Colors.grey[800],
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),

                        const SizedBox(height: 6),

                        // Ligne de statut + détails
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(icon, size: 16, color: color),
                                const SizedBox(width: 6),
                                Text(
                                  video.status,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: color,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (video.isDownloading) 
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: IconButton(
                                      icon: const Icon(Icons.pause_circle_outline, size: 18, color: Colors.orange),
                                      onPressed: widget.onPause,
                                      tooltip: "Pause",
                                      constraints: const BoxConstraints(),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ),
                                if (video.status == "En pause")
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: IconButton(
                                      icon: const Icon(Icons.play_circle_outline, size: 18, color: Colors.green),
                                      onPressed: widget.onResume,
                                      tooltip: "Reprendre",
                                      constraints: const BoxConstraints(),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ),
                                if (video.availableFormats.isNotEmpty && !video.isDownloading && !video.isCompleted)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 12),
                                    child: InkWell(
                                      onTap: widget.onSelectFormat,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(
                                            color: theme.colorScheme.primary.withValues(alpha: 0.5),
                                            width: 1
                                          ),
                                        ),
                                        child: Text(
                                          video.selectedFormatId != null ? "Format: ${video.selectedFormatId}" : "Qualité Auto",
                                          style: TextStyle(
                                            fontSize: 10, 
                                            color: theme.colorScheme.primary,
                                            fontWeight: FontWeight.bold
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            Text(
                              progress == 1.0
                                  ? "100%"
                                  : "${(progress * 100).toStringAsFixed(0)}%",
                              style: TextStyle(
                                fontSize: 13,
                                color: color,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        if (video.isDownloading && (video.speed != null || video.eta != null))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (video.speed != null)
                                  Text(
                                    "Vitesse: ${video.speed}",
                                    style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                                  ),
                                if (video.eta != null)
                                  Text(
                                    "Restant: ${video.eta}",
                                    style: TextStyle(fontSize: 11, color: Colors.grey[400]),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackThumbnail() {
    return Shimmer.fromColors(
      baseColor: Colors.grey[900]!,
      highlightColor: Colors.grey[800]!,
      child: Container(
        color: Colors.grey[900],
        child: const Icon(
          Icons.broken_image_outlined,
          size: 36,
          color: Colors.white,
        ),
      ),
    );
  }

  (IconData, Color) _getStatusIconAndColor(VideoItem video, ThemeData theme) {
    if (video.isCompleted) return (Icons.check_circle, Colors.green);
    if (video.hasError) return (Icons.error, Colors.red);
    if (video.status == "Annulé") return (Icons.cancel, Colors.orange);
    if (video.status == "Planifié") return (Icons.schedule, Colors.purpleAccent);
    if (video.isDownloading) return (Icons.cloud_download, theme.colorScheme.primary);
    return (Icons.hourglass_bottom, Colors.grey);
  }
}
