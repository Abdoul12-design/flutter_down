import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/video_item.dart';

class DownloaderService {
  String? _ytDlpPath;
  String? _ffmpegPath;
  final Map<String, Process> _activeProcesses = {};

  /// Initialise les dépendances critiques (appelé au démarrage)
  Future<bool> initialize() async {
    try {
      _ytDlpPath = await _ensureYtDlp();
      _ffmpegPath = await _ensureFFmpeg();
      return true;
    } catch (e, stack) {
      debugPrint('Échec initialisation dépendances:\n$e\n$stack');
      return false;
    }
  }

  Future<String> _ensureYtDlp() async {
    if (_ytDlpPath != null) return _ytDlpPath!;

    String assetName;
    String execName;

    if (Platform.isWindows) {
      assetName = 'yt-dlp.exe';
      execName = 'yt-dlp.exe';
    } else if (Platform.isMacOS) {
      assetName = 'yt-dlp_macos';
      execName = 'yt-dlp';
    } else if (Platform.isLinux) {
      assetName = 'yt-dlp';
      execName = 'yt-dlp';
    } else {
      throw UnsupportedError('Plateforme non supportée: ${Platform.operatingSystem}');
    }

    final appSupport = await getApplicationSupportDirectory();
    final binDir = Directory(p.join(appSupport.path, 'bin'));
    await binDir.create(recursive: true);

    final target = File(p.join(binDir.path, execName));

    if (!await target.exists()) {
      try {
        final bytes = (await rootBundle.load('assets/bin/$assetName')).buffer.asUint8List();
        await target.writeAsBytes(bytes, flush: true);

        if (!Platform.isWindows) {
          await Process.run('chmod', ['+x', target.path]);
        }
      } catch (e) {
        throw Exception('Échec extraction yt-dlp:\nAsset: $assetName\n$e');
      }
    }

    // Test d'exécution rapide
    final test = await Process.run(target.path, ['--version'], runInShell: true);
    if (test.exitCode != 0) {
      throw Exception('Binaire yt-dlp non exécutable:\n${test.stderr}');
    }

    _ytDlpPath = target.path;
    return _ytDlpPath!;
  }

  Future<String?> _ensureFFmpeg() async {
    if (_ffmpegPath != null) return _ffmpegPath;

    String assetPath;
    String execName;

    if (Platform.isWindows) {
      assetPath = 'assets/ffmpeg/windows/ffmpeg.exe';
      execName = 'ffmpeg.exe';
    } else if (Platform.isMacOS) {
      assetPath = 'assets/ffmpeg/macos/ffmpeg';
      execName = 'ffmpeg';
    } else if (Platform.isLinux) {
      assetPath = 'assets/ffmpeg/linux/ffmpeg';
      execName = 'ffmpeg';
    } else {
      return null;
    }

    final binDir = Directory(p.join(
      (await getApplicationSupportDirectory()).path,
      'tools',
    ));
    await binDir.create(recursive: true);

    final target = File(p.join(binDir.path, execName));

    if (!await target.exists()) {
      try {
        final bytes = (await rootBundle.load(assetPath)).buffer.asUint8List();
        await target.writeAsBytes(bytes, flush: true);

        if (!Platform.isWindows) {
          await Process.run('chmod', ['+x', target.path]);
        }
      } catch (e) {
        debugPrint('Échec extraction FFmpeg: $e');
        return null;
      }
    }

    _ffmpegPath = target.path;
    return _ffmpegPath;
  }

  /// Analyse d'URLs (playlists ou simples)
  Future<List<VideoItem>> analyzeUrls(List<String> urls) async {
    if (urls.isEmpty) return [];

    final ytPath = await _ensureYtDlp();

    final args = [
      '--dump-json',
      '--flat-playlist',
      '--no-warnings',
      '--ignore-errors',
      ...urls,
    ];

    ProcessResult result;
    try {
      result = await Process.run(ytPath, args, runInShell: true);
    } catch (e) {
      throw Exception('Impossible de lancer yt-dlp: $e');
    }

    if (result.exitCode != 0) {
      final err = result.stderr.toString().trim();
      if (err.isNotEmpty) throw Exception('Analyse échouée (code ${result.exitCode})\n$err');
    }

    final lines = const LineSplitter().convert(result.stdout);
    final List<VideoItem> videos = [];

    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      try {
        final json = jsonDecode(line);
        // Injecter le titre de la playlist si présent dans le dictionnaire principal ou les entrées
        if (json['playlist_title'] == null && json['playlist'] != null) {
          json['playlist_title'] = json['playlist'];
        }
        
        final item = VideoItem.fromJson(json);
        if (item.url != null) videos.add(item);
      } catch (e) {
        debugPrint('Ligne JSON invalide: $e\n$line');
      }
    }

    return videos;
  }

  /// Téléchargement d'une seule vidéo
  Future<void> downloadSingle({
    required String url,
    required String format,
    required bool audioOnly,
    required String downloadDir,
    required Function(double) onProgress,
    required Function(String) onLog,
    required bool downloadThumbnails,
    required bool addMetadata,
    required bool downloadSubtitles,
    List<String>? subtitleLangs,
    required VideoItem video,
    String audioFormat = 'mp3',
    String audioBitrate = '192k',
    String? cookiesBrowser,
    String? filenameTemplate,
    bool organizeByPlaylist = false,
  }) async {
    final ytPath = await _ensureYtDlp();
    final ffmpegPath = await _ensureFFmpeg();

    // Use exact format ID if manually selected, otherwise default
    final effectiveFormat = video.selectedFormatId != null 
        ? video.selectedFormatId! 
        : (audioOnly ? 'bestaudio/best' : format);

    final sourceUrl = video.webpageUrl ?? url;

    // Base output template
    String outputTemplate = filenameTemplate ?? '%(title,video)s.%(ext)s';
    
    // Add playlist subfolder if enabled
    if (organizeByPlaylist && video.playlistTitle != null) {
      final safePlaylistTitle = video.playlistTitle!.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      outputTemplate = '$safePlaylistTitle/$outputTemplate';
    }

    final args = [
      '-f', effectiveFormat,
      '--no-mtime',
      '-P', downloadDir,
      '-o', outputTemplate,
      '--retries', '10',
      '--abort-on-unavailable-fragment',
      '--no-continue', 
    ];

    if (cookiesBrowser != null && cookiesBrowser.isNotEmpty) {
      args.add('--cookies-from-browser');
      args.add(cookiesBrowser);
    }

    args.add(sourceUrl);

    if (audioOnly) {
      args.insert(args.length - 1, '--extract-audio');
      args.insert(args.length - 1, '--audio-format');
      args.insert(args.length - 1, audioFormat);
      args.insert(args.length - 1, '--audio-quality');
      args.insert(args.length - 1, audioBitrate);
    }

    if (downloadThumbnails) {
      args.insertAll(args.length - 1, [
        '--write-thumbnail',
        '--convert-thumbnails', 'jpg',
        '-o', 'thumbnail:%(title)s_thumbnail.%(thumbnail_ext)s',
      ]);
    }
    
    if (addMetadata) {
      args.insert(args.length - 1, '--add-metadata');
      if (audioOnly) {
         args.insert(args.length - 1, '--embed-thumbnail');
      }
    }

    if (downloadSubtitles) {
      args.insert(args.length - 1, '--write-subs');
      if (subtitleLangs != null && subtitleLangs.isNotEmpty) {
        args.insert(args.length - 1, '--sub-langs');
        args.insert(args.length - 1, subtitleLangs.join(','));
      } else {
        args.insert(args.length - 1, '--sub-langs');
        args.insert(args.length - 1, 'all'); 
      }
    }

    if (ffmpegPath != null) {
      args.insert(0, '--ffmpeg-location');
      args.insert(1, ffmpegPath);
    }
    
    // Debug constructed arguments
    debugPrint('yt-dlp args: $args');

    Process process;
    try {
      process = await Process.start(ytPath, args, runInShell: true);
      _activeProcesses[video.url!] = process;
    } catch (e) {
      throw Exception('Impossible de lancer le processus: $e');
    }

    process.stdout.transform(utf8.decoder).listen((data) {
      onLog(data.trim());
      
      // Progress
      final progressMatch = RegExp(r'(\d{1,3}\.\d)%').firstMatch(data);
      if (progressMatch != null) {
        final pct = double.tryParse(progressMatch.group(1)!) ?? 0.0;
        onProgress(pct / 100);
      }

      // Speed
      final speedMatch = RegExp(r'at\s+(\d+\.?\d*[kMG]?i?B/s)').firstMatch(data);
      if (speedMatch != null) {
        video.speed = speedMatch.group(1);
      }

      // ETA
      final etaMatch = RegExp(r'ETA\s+(\d{2}:\d{2}(?::\d{2})?)').firstMatch(data);
      if (etaMatch != null) {
        video.eta = etaMatch.group(1);
      }
    });

    process.stderr.transform(utf8.decoder).listen((err) {
      onLog('[ERR] $err');
    });

    final exitCode = await process.exitCode;
    _activeProcesses.remove(video.url);

    // Mise à jour miniature locale si téléchargée
    if (exitCode == 0 && downloadThumbnails) {
      final possible = [
        '${video.title}_thumbnail.jpg',
        '${video.title}.jpg',
        '${video.title}.webp',
      ];

      for (final name in possible) {
        final thumbPath = p.join(downloadDir, name);
        if (File(thumbPath).existsSync()) {
          video.localThumbnailPath = thumbPath;
          break;
        }
      }
    }

    if (exitCode != 0) {
      throw Exception('Échec téléchargement (code $exitCode)');
    }
  }

  /// Annule (ou met en pause) un téléchargement spécifique
  Future<void> cancelDownload(String url) async {
    final process = _activeProcesses[url];
    if (process != null) {
      try {
        process.kill(ProcessSignal.sigint);
        await Future.delayed(const Duration(milliseconds: 500));
        
        // Check if still running (quick check not perfect but sufficient)
         if (_activeProcesses.containsKey(url)) {
            process.kill(ProcessSignal.sigterm);
         }
      } catch (e) {
        debugPrint('Erreur annulation $url: $e');
      } finally {
        _activeProcesses.remove(url);
      }
    }
  }

  /// Pause is essentially cancellation in yt-dlp context (as it resumes on restart)
  Future<void> pauseDownload(String url) async {
    await cancelDownload(url);
  }

  /// Annule TOUT
  Future<void> cancelAll() async {
    final urls = _activeProcesses.keys.toList();
    for (final url in urls) {
      await cancelDownload(url);
    }
  }

  /// Ouvre le dossier de téléchargement
  Future<void> openDownloadFolder() async {
    final dir = await getDownloadsDirectory();
    if (dir == null) return;

    if (Platform.isWindows) {
      await Process.run('explorer', [dir.path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [dir.path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [dir.path]);
    }
  }

  /// Obtenir le répertoire de téléchargement
  Future<Directory> getDownloadDirectory() async {
    final dir = await getDownloadsDirectory();
    return dir ?? Directory.current;
  }

  /// Obtenir le répertoire de sauvegarde des dépendances (pour débogage)
  Future<Directory> getSupportDirectory() async {
    return getApplicationSupportDirectory();
  }

  /// Obtenir le répertoire des miniatures
  Future<Directory> getThumbnailDirectory() async {
    final appDoc = await getApplicationDocumentsDirectory();
    final thumbDir = Directory(p.join(appDoc.path, 'dado_downloader', 'thumbnails'));
    if (!await thumbDir.exists()) {
      await thumbDir.create(recursive: true);
    }
    return thumbDir;
  }

  /// Télécharge une miniature depuis une URL
  Future<String?> downloadThumbnail(String? url, String title) async {
    if (url == null || url.isEmpty) return null;

    try {
      final thumbDir = await getThumbnailDirectory();
      final extension = url.split('.').last.split('?').first;
      // Clean title for filename
      final safeTitle = title.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final fileName = '${safeTitle}_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final file = File(p.join(thumbDir.path, fileName));

      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        await file.writeAsBytes(response.bodyBytes);
        return file.path;
      }
    } catch (e) {
      debugPrint('Erreur downloadThumbnail: $e');
    }
    return null;
  }

  /// Vérifie si yt-dlp est disponible
  Future<bool> isYtDlpAvailable() async {
    try {
      final path = await _ensureYtDlp();
      return path.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Vérifie si FFmpeg est disponible
  Future<bool> isFFmpegAvailable() async {
    try {
      final path = await _ensureFFmpeg();
      return path != null;
    } catch (e) {
      return false;
    }
  }

  /// Met à jour yt-dlp
  Future<String> updateYtDlp() async {
    final ytPath = await _ensureYtDlp();
    try {
      final result = await Process.run(ytPath, ['-U'], runInShell: true);
      if (result.exitCode == 0) {
        return result.stdout.toString().trim();
      } else {
        return 'Erreur de mise à jour (code ${result.exitCode}): ${result.stderr}';
      }
    } catch (e) {
      return 'Erreur lors de la mise à jour: $e';
    }
  }
}
