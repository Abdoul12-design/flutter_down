import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/download_history_item.dart';
import '../models/video_item.dart';

class PersistenceService {
  static const String _historyFileName = 'download_history.json';
  static const String _lastAnalysisFileName = 'last_analysis.json';

  Future<File> _getFile(String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'dado_downloader', filename));
  }

  Future<void> _ensureDirectoryExists(File file) async {
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
  }

  // --- Last Analysis Persistence ---

  Future<void> saveLastAnalysis(List<VideoItem> videos) async {
    try {
      final file = await _getFile(_lastAnalysisFileName);
      await _ensureDirectoryExists(file);
      
      final jsonList = videos.map((v) => v.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint('Error saving last analysis: $e');
    }
  }

  Future<List<VideoItem>> loadLastAnalysis() async {
    try {
      final file = await _getFile(_lastAnalysisFileName);
      if (!await file.exists()) return [];

      final content = await file.readAsString();
      final List<dynamic> jsonList = jsonDecode(content);
      
      return jsonList
          .map((json) => VideoItem.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('Error loading last analysis: $e');
      return [];
    }
  }

  // --- History Persistence ---

  Future<void> addToHistory(DownloadHistoryItem item) async {
    try {
      final history = await loadHistory();
      // Add to beginning of list
      history.insert(0, item);
      
      final file = await _getFile(_historyFileName);
      await _ensureDirectoryExists(file);
      
      final jsonList = history.map((h) => h.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint('Error adding to history: $e');
    }
  }

  Future<List<DownloadHistoryItem>> loadHistory() async {
    try {
      final file = await _getFile(_historyFileName);
      if (!await file.exists()) return [];

      final content = await file.readAsString();
      final List<dynamic> jsonList = jsonDecode(content);
      
      return jsonList
          .map((json) => DownloadHistoryItem.fromJson(json))
          .toList();
    } catch (e) {
      debugPrint('Error loading history: $e');
      return [];
    }
  }

  Future<void> clearHistory() async {
    try {
      final history = await loadHistory();
      for (final item in history) {
        if (item.thumbnailPath != null && item.thumbnailPath!.contains('dado_downloader/thumbnails')) {
          final file = File(item.thumbnailPath!);
          if (await file.exists()) {
            await file.delete();
          }
        }
      }

      final file = await _getFile(_historyFileName);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Error clearing history: $e');
    }
  }
  
  Future<void> removeFromHistory(String id) async {
     try {
      final history = await loadHistory();
      final itemToRemove = history.firstWhere((item) => item.id == id);
      
      // Delete thumbnail if it's in our managed directory
      if (itemToRemove.thumbnailPath != null && itemToRemove.thumbnailPath!.contains('dado_downloader/thumbnails')) {
        final thumbFile = File(itemToRemove.thumbnailPath!);
        if (await thumbFile.exists()) {
          await thumbFile.delete();
        }
      }

      history.removeWhere((item) => item.id == id);
      
      final file = await _getFile(_historyFileName);
      await _ensureDirectoryExists(file);
      
      final jsonList = history.map((h) => h.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint('Error removing from history: $e');
    }
  }

  Future<void> updateHistoryItem(DownloadHistoryItem updatedItem) async {
    try {
      final history = await loadHistory();
      final index = history.indexWhere((item) => item.id == updatedItem.id);
      
      if (index != -1) {
        history[index] = updatedItem;
        
        final file = await _getFile(_historyFileName);
        await _ensureDirectoryExists(file);
        
        final jsonList = history.map((h) => h.toJson()).toList();
        await file.writeAsString(jsonEncode(jsonList));
      }
    } catch (e) {
      debugPrint('Error updating history item: $e');
    }
  }
}
