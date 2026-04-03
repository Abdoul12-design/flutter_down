import 'package:intl/intl.dart';
import 'dart:async'; // added
import 'package:path/path.dart' as p; // added
import 'package:provider/provider.dart'; // added
import 'package:window_manager/window_manager.dart';
import '../providers/settings_provider.dart'; // added
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/video_list_tile.dart';
import '../widgets/scheduler_dialog.dart';
import '../models/video_item.dart';
import '../services/downloader_service.dart';
import '../services/persistence_service.dart';
import '../models/download_history_item.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart' as app;
import 'package:desktop_drop/desktop_drop.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _urlController = TextEditingController();

  final DownloaderService _downloaderService = DownloaderService();
  final PersistenceService _persistenceService = PersistenceService();
  final List<VideoItem> _analyzedVideos = [];
  final List<VideoItem> _downloadingVideos = [];
  final Set<int> _selectedIndices = {};
  final ScrollController _scrollController = ScrollController();
  Timer? _clipboardTimer;
  Timer? _schedulerTimer;
  
  bool _isAnalyzing = false;
  bool _isDownloading = false;
  bool _isCompact = false;
  bool _audioOnly = false;
  bool _downloadThumbnails = true;
  bool _addMetadata = true;
  bool _downloadSubtitles = false;
  String _format = 'bestvideo[height<=1080]+bestaudio/best';
  String _analyzeStatus = '';
  double _overallProgress = 0.0;
  int _completedDownloads = 0;
  int _totalDownloads = 0;
  
  // Pagination
  int _currentPage = 1;
  final int _videosPerPage = 5;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _initializeService();
    _loadLastAnalysis();
    // Delay clipboard check slightly to avoid context issues during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkClipboard();
      _setupClipboardTimer();
      _startSchedulerTimer();
    });
  }

  void _setupClipboardTimer() {
    _clipboardTimer?.cancel();
    _clipboardTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted) return;
      final autoAnalyze = context.read<SettingsProvider>().autoAnalyzeClipboard;
      if (autoAnalyze) {
        _checkClipboard(isAuto: true);
      }
    });
  }

  void _startSchedulerTimer() {
    _schedulerTimer?.cancel();
    _schedulerTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      _checkScheduledDownloads();
    });
  }

  Future<void> _checkScheduledDownloads() async {
    if (!mounted) return;
    
    final now = DateTime.now();
    final toStart = <VideoItem>[];

    // Check analyzed videos that are scheduled
    for (final video in _analyzedVideos) {
      if (video.scheduledTime != null && 
          video.status == "Planifié" && 
          video.scheduledTime!.isBefore(now)) {
            toStart.add(video);
      }
    }
    
    if (toStart.isNotEmpty) {
      
      // Temporarily select them to run startDownloads logic or just run them directly
      // Better to run directly to avoid messing with current selection
      
      setState(() {
         // Mark as ready to start
          for (final v in toStart) {
            v.status = "En attente"; // Reset status so they get picked up? 
           // actually _startDownloads converts selection.
         }
      });

      // We need a way to start specific videos. 
      // Let's refactor _startDownloads to accept a list, or just use _restartSingleDownload equivalent.
      
      toStart.forEach(_resumeDownload);
      
      // Notify user
       await _showNotification(id: 999, title: "Planification", body: "${toStart.length} téléchargement(s) démarré(s)");
    }
  }

  @override
  void dispose() {
    _clipboardTimer?.cancel();
    _schedulerTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkClipboard();
    }
  }

  Future<void> _toggleCompactMode() async {
    setState(() => _isCompact = !_isCompact);
    if (_isCompact) {
      await windowManager.setMinimumSize(const Size(400, 300));
      await windowManager.setSize(const Size(450, 600));
    } else {
      await windowManager.setMinimumSize(const Size(800, 600));
      await windowManager.setSize(const Size(1000, 800));
    }
  }

  Future<void> _checkClipboard({bool isAuto = false}) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && (text.startsWith('http://') || text.startsWith('https://'))) {
       if (!mounted) return;
       // Skip if already in controller or already analyzed
       if (_urlController.text.contains(text)) return;
       if (_analyzedVideos.any((v) => v.url == text)) return;
       
       if (isAuto) {
         _urlController.text = text;
         await _analyzeUrls();
       } else {
         ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(
             content: Text('Lien détecté: ${text.length > 40 ? "${text.substring(0, 37)}..." : text}'),
             action: SnackBarAction(
               label: 'Analyser',
               onPressed: () {
                 _urlController.text = text;
                 _analyzeUrls();
               },
             ),
             duration: const Duration(seconds: 4),
           ),
         );
       }
    }
  }

  Future<void> _initializeService() async {
    final initialized = await _downloaderService.initialize();
    if (!initialized && mounted) {
      _showSnackBar('Erreur d\'initialisation des dépendances', isError: true);
    }
  }

  Future<void> _loadLastAnalysis() async {
    final videos = await _persistenceService.loadLastAnalysis();
    if (videos.isNotEmpty && mounted) {
      setState(() {
        _analyzedVideos.addAll(videos);
      });
    }
  }

  Future<void> _clearResults() async {
    setState(() {
      _analyzedVideos.clear();
      _selectedIndices.clear();
    });
    await _persistenceService.saveLastAnalysis([]);
  }

  void _deleteVideo(int index) {
    setState(() {
      _analyzedVideos.removeAt(index);
      // Ajuster les indices sélectionnés
      final oldIndices = Set<int>.from(_selectedIndices);
      _selectedIndices.clear();
      for (final i in oldIndices) {
        if (i < index) {
          _selectedIndices.add(i);
        } else if (i > index) {
          _selectedIndices.add(i - 1);
        }
      }
    });
    _persistenceService.saveLastAnalysis(_analyzedVideos);
  }

  Future<void> _copyVideoUrl(VideoItem video) async {
    if (video.url != null) {
      await Clipboard.setData(ClipboardData(text: video.url!));
      _showSnackBar('URL copiée dans le presse-papiers');
    }
  }

  Future<void> _analyzeUrls() async {
    final urlsText = _urlController.text.trim();
    if (urlsText.isEmpty) return;

    setState(() {
      _isAnalyzing = true;
      _selectedIndices.clear();
      _currentPage = 1;
      _analyzeStatus = 'Analyse en cours...';
    });

    try {
      final urls = urlsText.split('\n').where((url) => url.trim().isNotEmpty).toList();
      final videos = await _downloaderService.analyzeUrls(urls);
      
      if (!mounted) return;
      
      final existingUrls = {
        ..._analyzedVideos.map((v) => v.url),
        ..._downloadingVideos.map((v) => v.url),
      };

      final List<VideoItem> newVideos = [];
      int skippedCount = 0;

      for (final video in videos) {
        if (existingUrls.contains(video.url)) {
          skippedCount++;
        } else {
          newVideos.add(video);
          existingUrls.add(video.url); // prevent duplicates within the same batch
        }
      }

      setState(() {
        _analyzedVideos.addAll(newVideos);
        _analyzeStatus = 'Analyse terminée';
      });
      
      await _persistenceService.saveLastAnalysis(_analyzedVideos);
      
      // Auto-add analyzed videos to history as 'analyzed'
      for (final video in newVideos) {
        // Download thumbnail locally
        if (video.thumbnail != null) {
          final localPath = await _downloaderService.downloadThumbnail(
            video.thumbnail, 
            video.title ?? 'thumb'
          );
          video.localThumbnailPath = localPath;
        }

        final hId = "analyzed_${video.url.hashCode}_${DateTime.now().millisecondsSinceEpoch}";
        video.historyId = hId;

        final historyItem = DownloadHistoryItem(
          id: hId,
          title: video.title ?? 'Sans titre',
          url: video.url!,
          webpageUrl: video.webpageUrl,
          filePath: '',
          thumbnailPath: video.localThumbnailPath,
          date: DateTime.now(),
          format: _format,
          status: "analyzed",
        );
        await _persistenceService.addToHistory(historyItem);
      }
      
      String message = '${newVideos.length} nouvelle(s) vidéo(s) trouvée(s)';
      if (skippedCount > 0) {
        message += ' ($skippedCount doublon(s) ignoré(s))';
      }
      _showSnackBar(message);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Erreur d\'analyse: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  Future<void> _stopAnalysis() async {
    // Note: Analysis via Process.run is not easily cancellable without PID tracking.
    // For now we just reset the UI state.
    // await _downloaderService.cancelCurrent(); 
    setState(() {
      _isAnalyzing = false;
      _analyzeStatus = 'Analyse annulée';
    });
    _showSnackBar('Analyse annulée');
  }

  Future<void> _startDownloads() async {
    if (_selectedIndices.isEmpty || _isDownloading) return;

    // Move selected videos to downloading list
    final selectedVideos = _selectedIndices.map((index) => _analyzedVideos[index]).toList();
    
    setState(() {
      // Remove from analyzed, add to downloading
      final List<int> sortedIndices = _selectedIndices.toList()..sort((a, b) => b.compareTo(a));
      sortedIndices.forEach(_analyzedVideos.removeAt);
      _selectedIndices.clear();
      _downloadingVideos.insertAll(0, selectedVideos);
      
      _isDownloading = true;
      _completedDownloads = 0;
      _totalDownloads = selectedVideos.length;
      _overallProgress = 0.0;
    });

    await _persistenceService.saveLastAnalysis(_analyzedVideos);
    
    if (!mounted) return;
    final settings = context.read<SettingsProvider>();
    final maxConcurrent = settings.maxConcurrentDownloads;

    try {
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir == null) throw Exception('Dossier introuvable');

      final List<VideoItem> queue = List.from(selectedVideos);
      final List<Future> tasks = [];

      Future<void> runDownload(VideoItem video) async {
        setState(() {
          video.isDownloading = true;
          video.status = "En cours";
        });
        
        // Create or update history item for the download
        final historyId = video.historyId ?? "dl_${video.url.hashCode}_${DateTime.now().millisecondsSinceEpoch}";
        final historyItem = DownloadHistoryItem(
          id: historyId,
          title: video.title ?? 'Sans titre',
          url: video.url!,
          webpageUrl: video.webpageUrl,
          filePath: p.join(downloadsDir.path, '${video.title}.${_audioOnly ? settings.preferredAudioFormat : "mp4"}'),
          thumbnailPath: video.localThumbnailPath,
          date: DateTime.now(),
          format: _format,
          status: "downloading",
          isAudio: _audioOnly,
          progress: 0.0,
        );
        
        if (video.historyId != null) {
          await _persistenceService.updateHistoryItem(historyItem);
        } else {
          await _persistenceService.addToHistory(historyItem);
          video.historyId = historyId;
        }

        try {
          await _downloaderService.downloadSingle(
            url: video.url!,
            format: _format,
            audioOnly: _audioOnly,
            downloadDir: downloadsDir.path,
            onProgress: (progress) {
              if (mounted) {
                setState(() {
                  video.progress = progress;
                });
                _persistenceService.updateHistoryItem(historyItem.copyWith(progress: progress));
              }
            },
            onLog: _handleLog, 
            downloadThumbnails: _downloadThumbnails,
            addMetadata: _addMetadata,
            downloadSubtitles: _downloadSubtitles,
            video: video,
            audioFormat: settings.preferredAudioFormat,
            audioBitrate: settings.audioBitrate,
            cookiesBrowser: settings.cookiesBrowser,
            filenameTemplate: settings.filenameTemplate,
            organizeByPlaylist: settings.organizeByPlaylist,
          );

          if (mounted) {
            setState(() {
              video.status = "Terminé";
              video.isDownloading = false;
              _completedDownloads++;
              _overallProgress = _completedDownloads / _totalDownloads;
            });

            await _persistenceService.updateHistoryItem(historyItem.copyWith(
              status: "completed",
              progress: 1.0,
              thumbnailPath: video.localThumbnailPath,
            ));
            
            await _showNotification(
              id: video.url.hashCode,
              title: 'Téléchargement terminé',
              body: video.title ?? 'Vidéo terminée',
            );
          }
        } catch (e) {
          if (mounted) {
            setState(() {
              video.status = "Erreur";
              video.errorMessage = e.toString();
              video.isDownloading = false;
              _completedDownloads++;
              _overallProgress = _completedDownloads / _totalDownloads;
            });
            await _persistenceService.updateHistoryItem(historyItem.copyWith(
              status: "failed",
              errorMessage: e.toString(),
            ));
            
            await _showNotification(
              id: video.url.hashCode,
              title: 'Erreur de téléchargement',
              body: video.title ?? 'Une erreur est survenue',
            );
          }
        }
      }

      // Parallel execution logic
      while (queue.isNotEmpty || tasks.isNotEmpty) {
        if (!mounted || !_isDownloading) break;

        // Fill task list up to maxConcurrent
        while (queue.isNotEmpty && tasks.length < maxConcurrent) {
          final video = queue.removeAt(0);
          final task = runDownload(video).then((_) {
            tasks.removeWhere((t) => false); // Just to satisfy then, we handle removal below
          });
          tasks.add(task);
          // Small delay to avoid starting all exactly at the same time and crashing yt-dlp
          await Future.delayed(const Duration(milliseconds: 200));
        }

        if (tasks.isNotEmpty) {
          // Wait for at least one task to finish
          await Future.any(tasks.map((t) => t.whenComplete(() => tasks.remove(t))));
        }
      }

      if (mounted) {
        if (_isDownloading) {
          _showSnackBar('$_completedDownloads/$_totalDownloads téléchargé(s)');
        }
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Erreur générale: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  Future<void> _stopDownloads() async {
    await _downloaderService.cancelAll();
    for (final video in _downloadingVideos) {
      if (video.isDownloading) {
        video.status = "Annulé";
        video.isDownloading = false;
      }
    }
    if (mounted) {
      setState(() {
        _isDownloading = false;
      });
      _showSnackBar('Téléchargements arrêtés');
    }
  }

  void _toggleSelectAll(bool? selectAll) {
    setState(() {
      if (selectAll == true) {
        _selectedIndices.addAll(List.generate(_analyzedVideos.length, (index) => index));
      } else {
        _selectedIndices.clear();
      }
    });
  }

  void _toggleSelectPage([bool? value]) {
    final startIndex = (_currentPage - 1) * _videosPerPage;
    final endIndex = startIndex + _videosPerPage;
    final pageIndices = List.generate(
      endIndex - startIndex, 
      (index) => startIndex + index
    ).where((index) => index < _analyzedVideos.length).toList();

    final allSelectedOnPage = pageIndices.every(_selectedIndices.contains);
    
    setState(() {
      if (allSelectedOnPage) {
        _selectedIndices.removeAll(pageIndices);
      } else {
        _selectedIndices.addAll(pageIndices);
      }
    });
  }

  void _toggleVideoSelection(int index, bool? selected) {
    setState(() {
      if (selected == true) {
        _selectedIndices.add(index);
      } else {
        _selectedIndices.remove(index);
      }
    });
  }

  Future<void> _openDownloadFolder() async {
    await _downloaderService.openDownloadFolder();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: Duration(seconds: isError ? 3 : 2),
      ),
    );
  }

  // Pagination
  int get _totalPages => (_analyzedVideos.length / _videosPerPage).ceil();
  
  List<VideoItem> get _currentPageVideos {
    final startIndex = (_currentPage - 1) * _videosPerPage;
    final endIndex = startIndex + _videosPerPage;
    return _analyzedVideos.sublist(
      startIndex,
      endIndex < _analyzedVideos.length ? endIndex : _analyzedVideos.length,
    );
  }
  
  void _nextPage() {
    if (_currentPage < _totalPages) {
      setState(() => _currentPage++);
    }
  }
  
  void _previousPage() {
    if (_currentPage > 1) {
      setState(() => _currentPage--);
    }
  }
  
  void _goToPage(int? page) {
    if (page != null && page >= 1 && page <= _totalPages) {
      setState(() => _currentPage = page);
    }
  }

  // Méthodes de mise à jour
  void _updateFormat(String? value) {
    if (value != null) setState(() => _format = value);
  }

  void _updateAudioOnly(bool? value) {
    if (value != null) setState(() => _audioOnly = value);
  }

  void _updateDownloadThumbnails(bool? value) {
    if (value != null) setState(() => _downloadThumbnails = value);
  }

  void _updateAddMetadata(bool? value) {
    if (value != null) setState(() => _addMetadata = value);
  }

  void _updateDownloadSubtitles(bool? value) {
    if (value != null) setState(() => _downloadSubtitles = value);
  }

  // Méthode pour gérer le log (maintenant utilisée)
  void _handleLog(String log) {
    debugPrint('Téléchargement: $log');
  }





  Future<void> _showFormatSelectionDialog(VideoItem video) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: GestureDetector(
          onTap: () async {
            if (video.webpageUrl != null) {
              await launchUrl(Uri.parse(video.webpageUrl!));
            }
          },
          child: Text(
            'Formats: ${video.title}',
            style: const TextStyle(color: Colors.cyanAccent, decoration: TextDecoration.underline),
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
               ListTile(
                 title: const Text('Qualité Automatique (Défaut)'),
                 leading: video.selectedFormatId == null ? const Icon(Icons.check, color: Colors.green) : null,
                 onTap: () {
                   setState(() {
                     video.selectedFormatId = null;
                   });
                   Navigator.pop(context);
                 },
               ),
               const Divider(),
               Expanded(
                 child: ListView.builder(
                   shrinkWrap: true,
                   itemCount: video.availableFormats.length,
                   itemBuilder: (context, index) {
                     final fmt = video.availableFormats[index];
                     final isSelected = video.selectedFormatId == fmt.formatId;
                     return ListTile(
                       dense: true,
                       selected: isSelected,
                       leading: isSelected ? const Icon(Icons.check, color: Colors.green) : null,
                       title: Text("${fmt.resolution ?? 'N/A'} • ${fmt.extension ?? '?'}"),
                       subtitle: Text("${fmt.formatId} • ${fmt.formattedSize} • ${fmt.note ?? ''}"),
                       trailing: Text(fmt.vcodec ?? '', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                       onTap: () {
                         setState(() {
                           video.selectedFormatId = fmt.formatId;
                         });
                         Navigator.pop(context);
                       },
                     );
                   },
                 ),
               ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
        ],
      ),
    );
  }

  List<Widget> _buildGroupedVideos(List<VideoItem> pageVideos, int pageStartIndex) {
    final List<Widget> widgets = [];
    final Map<String?, List<MapEntry<int, VideoItem>>> groups = {};

    for (int i = 0; i < pageVideos.length; i++) {
      final globalIndex = pageStartIndex + i;
      final video = pageVideos[i];
      final title = video.playlistTitle; // Peut être null
      groups.putIfAbsent(title, () => []).add(MapEntry(globalIndex, video));
    }

    groups.forEach((playlistTitle, entries) {
      if (playlistTitle != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.playlist_play, color: Colors.cyanAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    playlistTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.cyanAccent),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => _togglePlaylistSelection(entries),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: const Text('Tout sélectionner', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        );
      }

      for (final entry in entries) {
        final globalIndex = entry.key;
        final video = entry.value;
        final indexInPage = globalIndex - pageStartIndex;

        widgets.add(
          TweenAnimationBuilder<double>(
            duration: Duration(milliseconds: 300 + (indexInPage * 100)),
            curve: Curves.easeOutCubic,
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, value, child) {
              return Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 10 * (1 - value)),
                  child: child,
                ),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              child: VideoListTile(
                video: video,
                selected: _selectedIndices.contains(globalIndex),
                onChanged: (selected) => _toggleVideoSelection(globalIndex, selected),
                onSelectFormat: () => _showFormatSelectionDialog(video),
                onDelete: () => _deleteVideo(globalIndex),
                onCopy: () => _copyVideoUrl(video),
              ),
            ),
          ),
        );
      }
    });

    return widgets;
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final VideoItem item = _analyzedVideos.removeAt(oldIndex);
      _analyzedVideos.insert(newIndex, item);
      
      // Update selected indices
      final oldSelected = Set<int>.from(_selectedIndices);
      _selectedIndices.clear();
      for (final i in oldSelected) {
        if (i == oldIndex) {
          _selectedIndices.add(newIndex);
        } else if (oldIndex < newIndex) {
          if (i > oldIndex && i <= newIndex) {
            _selectedIndices.add(i - 1);
          } else {
            _selectedIndices.add(i);
          }
        } else {
          if (i >= newIndex && i < oldIndex) {
            _selectedIndices.add(i + 1);
          } else {
            _selectedIndices.add(i);
          }
        }
      }
    });
    _persistenceService.saveLastAnalysis(_analyzedVideos);
  }

  Widget _buildAnalyzedList(List<VideoItem> pageVideos, int pageStartIndex) {
    final hasPlaylists = _analyzedVideos.any((v) => v.playlistTitle != null);
    
    if (hasPlaylists) {
       return Column(children: _buildGroupedVideos(pageVideos, pageStartIndex));
    }

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: pageVideos.length,
      onReorder: (oldIdx, newIdx) => _onReorder(pageStartIndex + oldIdx, pageStartIndex + newIdx),
      itemBuilder: (context, index) {
        final globalIndex = pageStartIndex + index;
        final video = pageVideos[index];
        return Container(
          key: ValueKey(video.url ?? globalIndex.toString()),
          margin: const EdgeInsets.only(bottom: 6),
          child: VideoListTile(
            video: video,
            selected: _selectedIndices.contains(globalIndex),
            onChanged: (selected) => _toggleVideoSelection(globalIndex, selected),
            onSelectFormat: () => _showFormatSelectionDialog(video),
            onDelete: () => _deleteVideo(globalIndex),
            onCopy: () => _copyVideoUrl(video),
          ),
        );
      },
    );
  }

  void _togglePlaylistSelection(List<MapEntry<int, VideoItem>> entries) {
    setState(() {
      final allSelected = entries.every((e) => _selectedIndices.contains(e.key));
      if (allSelected) {
        for (final e in entries) {
           _selectedIndices.remove(e.key);
        }
      } else {
        for (final e in entries) {
           _selectedIndices.add(e.key);
        }
      }
    });
  }

  Future<void> _showNotification({required int id, required String title, required String body}) async {
    const LinuxNotificationDetails linuxDetails = LinuxNotificationDetails();
    const NotificationDetails notificationDetails = NotificationDetails(linux: linuxDetails);
    await app.notifications.show(id, title, body, notificationDetails);
  }

  @override
  Widget build(BuildContext context) {
    final currentPageVideos = _currentPageVideos;
    final startIndex = (_currentPage - 1) * _videosPerPage;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text("Dado Downloader"),
        actions: [
          IconButton(
            icon: const Icon(Icons.history, size: 20),
            onPressed: () async {
              final result = await Navigator.pushNamed(context, '/history');
              if (result is String && mounted) {
                _urlController.text = result;
                await _analyzeUrls();
              }
            },
            tooltip: "Historique",
          ),
          IconButton(
            icon: const Icon(Icons.folder_open, size: 20),
            onPressed: _openDownloadFolder,
            tooltip: "Ouvrir le dossier",
          ),
          IconButton(
            icon: Icon(_isCompact ? Icons.unfold_more : Icons.unfold_less),
            onPressed: _toggleCompactMode,
            tooltip: _isCompact ? "Mode standard" : "Mode compact",
          ),
          IconButton(
            icon: const Icon(Icons.settings, size: 20),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
            tooltip: "Paramètres",
          ),
        ],
      ),
      body: DropTarget(
        onDragDone: (detail) {
          // Check if it's a link or file
          final urls = detail.files.map((f) => f.path).toList();
          if (urls.isNotEmpty) {
            _urlController.text = urls.join('\n');
            _analyzeUrls();
          }
        },
        child: Scrollbar(
          controller: _scrollController,
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_isCompact) ...[
                   // Section URLs - COMPACTE
                   Card(
                  elevation: 2,
                  child: DropTarget(
                    onDragDone: (detail) async {
                      final urls = detail.files.map((f) => f.path).toList();
                      if (urls.isNotEmpty) {
                        _urlController.text = urls.join('\n');
                        await _analyzeUrls();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "URLs des vidéos",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            "Collez ou glissez des liens ici",
                            style: TextStyle(color: Colors.cyanAccent, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _urlController,
                            decoration: InputDecoration(
                              hintText: "https://youtube.com/watch?v=...",
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              contentPadding: const EdgeInsets.all(10),
                            ),
                            maxLines: 2,
                            minLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _isAnalyzing ? null : _analyzeUrls,
                              icon: _isAnalyzing
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.search, size: 16),
                              label: Text(
                                _isAnalyzing ? "Analyse..." : "Analyser",
                                style: const TextStyle(fontSize: 13),
                              ),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                          ),
                          if (_isAnalyzing) ...[
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _stopAnalysis,
                              icon: const Icon(Icons.stop, size: 16),
                              label: const Text('Arrêter', style: TextStyle(fontSize: 13)),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (_isAnalyzing && _analyzeStatus.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _analyzeStatus,
                            style: const TextStyle(fontSize: 11, color: Colors.grey, fontStyle: FontStyle.italic),
                          ),
                        ),
                    
                    const SizedBox(height: 10),

              // Section options - COMPACTE
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Options de téléchargement",
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _format,
                              items: const [
                                DropdownMenuItem(
                                  value: 'bestvideo[height<=1080]+bestaudio/best',
                                  child: Text('1080p (max)', style: TextStyle(fontSize: 13)),
                                ),
                                DropdownMenuItem(
                                  value: 'bestvideo[height<=720]+bestaudio/best',
                                  child: Text('720p', style: TextStyle(fontSize: 13)),
                                ),
                                DropdownMenuItem(
                                  value: 'bestvideo[height<=480]+bestaudio/best',
                                  child: Text('480p', style: TextStyle(fontSize: 13)),
                                ),
                                DropdownMenuItem(
                                  value: 'best',
                                  child: Text('Meilleure qualité', style: TextStyle(fontSize: 13)),
                                ),
                              ],
                              onChanged: _isDownloading ? null : _updateFormat,
                              decoration: const InputDecoration(
                                labelText: 'Qualité',
                                labelStyle: TextStyle(fontSize: 13),
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                              isExpanded: true,
                              isDense: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 130,
                            child: CheckboxListTile(
                              title: const Text('Audio seulement', style: TextStyle(fontSize: 12)),
                              value: _audioOnly,
                              onChanged: _isDownloading ? null : _updateAudioOnly,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        title: const Text('Télécharger les miniatures', style: TextStyle(fontSize: 12)),
                        value: _downloadThumbnails,
                        onChanged: _isDownloading ? null : _updateDownloadThumbnails,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: CheckboxListTile(
                              title: const Text('Métadonnées (Cover)', style: TextStyle(fontSize: 12)),
                              value: _addMetadata,
                              onChanged: _isDownloading ? null : _updateAddMetadata,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          Expanded(
                            child: CheckboxListTile(
                              title: const Text('Sous-titres', style: TextStyle(fontSize: 12)),
                              value: _downloadSubtitles,
                              onChanged: _isDownloading ? null : _updateDownloadSubtitles,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

              // Section liste des vidéos - COMPACTE
              if (_analyzedVideos.isNotEmpty) ...[
                Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Vidéos à télécharger (${_analyzedVideos.length})',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  onPressed: _isAnalyzing ? null : _clearResults,
                                  icon: const Icon(Icons.clear_all, size: 20),
                                  tooltip: "Effacer les résultats",
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                                const SizedBox(width: 12),
                                Checkbox(
                                  value: _selectedIndices.length == _analyzedVideos.length && _analyzedVideos.isNotEmpty,
                                  tristate: true,
                                  onChanged: _isDownloading ? null : _toggleSelectAll,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                const Text('Tout', style: TextStyle(fontSize: 11)),
                                const SizedBox(width: 8),
                                Checkbox(
                                  value: _currentPageVideos.isNotEmpty && 
                                         _currentPageVideos.asMap().keys.every(
                                           (index) => _selectedIndices.contains(startIndex + index)
                                         ),
                                  onChanged: _isDownloading ? null : _toggleSelectPage,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                const Text('Page', style: TextStyle(fontSize: 11)),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        _buildAnalyzedList(currentPageVideos, startIndex),

                        // Pagination - COMPACTE
                        if (_totalPages > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  onPressed: _currentPage > 1 ? _previousPage : null,
                                  icon: const Icon(Icons.chevron_left, size: 18),
                                  padding: const EdgeInsets.all(4),
                                  iconSize: 18,
                                ),
                                
                                DropdownButton<int>(
                                  value: _currentPage,
                                  onChanged: _isDownloading ? null : _goToPage,
                                  items: List.generate(_totalPages, (index) => index + 1)
                                    .map((page) => DropdownMenuItem(
                                          value: page,
                                          child: Text('Page $page', style: const TextStyle(fontSize: 12)),
                                        ))
                                    .toList(),
                                  isDense: true,
                                  underline: Container(),
                                ),
                                
                                Text(
                                  ' sur $_totalPages',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                
                                IconButton(
                                  onPressed: _currentPage < _totalPages ? _nextPage : null,
                                  icon: const Icon(Icons.chevron_right, size: 18),
                                  padding: const EdgeInsets.all(4),
                                  iconSize: 18,
                                ),
                                
                                const SizedBox(width: 6),
                                
                                Text(
                                  '(${startIndex + 1}-${startIndex + currentPageVideos.length}/${_analyzedVideos.length})',
                                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                
                // BOUTON TÉLÉCHARGER POUR LA CARTE ANALYSE
                if (_selectedIndices.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: _isDownloading ? null : _startDownloads,
                            icon: const Icon(Icons.download, size: 18),
                            label: Text(
                              'Télécharger (${_selectedIndices.length})',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isDownloading ? null : _showSchedulerDialog,
                            icon: const Icon(Icons.schedule, size: 18),
                            label: const Text('Planifier'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
              ],

              // SECTION TÉLÉCHARGEMENTS ACTIFS
              if (_downloadingVideos.isNotEmpty) ...[
                Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Téléchargements en cours',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            if (_isDownloading)
                              Row(
                                children: [
                                  Text(
                                    '${(_overallProgress * 100).toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 100,
                                    child: LinearProgressIndicator(
                                      value: _overallProgress,
                                      minHeight: 8,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ..._downloadingVideos.map((video) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: VideoListTile(
                            video: video,
                            selected: false,
                            onChanged: (_) {}, // Pas de sélection ici
                            onSelectFormat: null, // Déjà sélectionné
                            onCopy: () => _copyVideoUrl(video),
                            onPause: () => _pauseDownload(video),
                            onResume: () => _resumeDownload(video),
                            onDelete: () {
                               if (video.isDownloading) {
                                 _showSnackBar('Impossible de supprimer un téléchargement actif', isError: true);
                               } else {
                                 setState(() => _downloadingVideos.remove(video));
                               }
                            },
                          ),
                        )),
                        if (_isDownloading)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _stopDownloads,
                                icon: const Icon(Icons.stop),
                                label: const Text("Tout arrêter"),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red,
                                  side: const BorderSide(color: Colors.red),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],


              // Message quand aucune vidéo
              if (_analyzedVideos.isEmpty && _downloadingVideos.isEmpty && !_isAnalyzing)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        Icon(Icons.playlist_play, size: 40, color: Colors.grey.shade600),
                        const SizedBox(height: 10),
                        const Text(
                          "Aucune vidéo",
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                        const Text(
                          "Analysez des URLs pour afficher les vidéos",
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
              
              const SizedBox(height: 20),
            ],
          ),
      ),
    ),
  ),
);
}


  Future<void> _showSchedulerDialog() async {
    final now = DateTime.now();
    final initialDate = now;
    final initialTime = TimeOfDay.fromDateTime(now.add(const Duration(minutes: 5)));
    
    final scheduledDateTime = await showDialog<DateTime>(
      context: context,
      builder: (context) => SchedulerDialog(
        initialDate: initialDate,
        initialTime: initialTime,
      ),
    );

    if (scheduledDateTime != null) {
       setState(() {
         for (final index in _selectedIndices) {
           if (index < _analyzedVideos.length) {
             final video = _analyzedVideos[index];
             video.scheduledTime = scheduledDateTime;
             video.status = "Planifié";
           }
         }
       });
       
       if (!mounted) return;
       ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content: Text('Téléchargement planifié pour ${DateFormat('dd/MM HH:mm').format(scheduledDateTime)}')),
       );
    }
  }

  Future<void> _pauseDownload(VideoItem video) async {
    if (video.url != null) {
      await _downloaderService.pauseDownload(video.url!);
      setState(() {
        video.isDownloading = false;
        video.status = "En pause";
      });
    }
  }

  void _resumeDownload(VideoItem video) {
    setState(() {
       video.status = "Reprise...";
       video.isDownloading = true;
    });
    _restartSingleDownload(video);
  }
  
  Future<void> _restartSingleDownload(VideoItem video) async {
     final settings = context.read<SettingsProvider>();
     final downloadsDir = await getDownloadsDirectory();
     if (downloadsDir == null) return;

     video.isDownloading = true;
     video.status = "En cours";
     
     try {
          await _downloaderService.downloadSingle(
            url: video.url!,
            format: _format,
            audioOnly: _audioOnly,
            downloadDir: downloadsDir.path,
            onProgress: (progress) {
              if (mounted) {
                setState(() {
                  video.progress = progress;
                });
              }
            },
            onLog: _handleLog, 
            downloadThumbnails: _downloadThumbnails,
            addMetadata: _addMetadata,
            downloadSubtitles: _downloadSubtitles,
            video: video,
            audioFormat: settings.preferredAudioFormat,
            audioBitrate: settings.audioBitrate,
            cookiesBrowser: settings.cookiesBrowser,
            filenameTemplate: settings.filenameTemplate,
            organizeByPlaylist: settings.organizeByPlaylist,
          );

          if (mounted) {
            setState(() {
              video.status = "Terminé";
              video.isDownloading = false;
            });
            
             await _showNotification(
              id: video.url.hashCode,
              title: 'Téléchargement terminé',
              body: video.title ?? 'Vidéo terminée',
            );
          }
     } catch (e) {
          if (mounted) {
            setState(() {
              if (video.status == "En pause") return;
              video.status = "Erreur";
              video.errorMessage = e.toString();
              video.isDownloading = false;
            });
          }
     }
  }
}
