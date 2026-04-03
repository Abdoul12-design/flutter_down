import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

class SettingsService {
  static const String _themeModeKey = 'theme_mode';
  static const String _themeNameKey = 'theme_name';
  static const String _downloadPathKey = 'download_path';
  static const String _autoAnalyzeClipboardKey = 'auto_analyze_clipboard';
  static const String _maxConcurrentDownloadsKey = 'max_concurrent_downloads';
  static const String _preferredAudioFormatKey = 'preferred_audio_format';
  static const String _audioBitrateKey = 'audio_bitrate';
  static const String _cookiesBrowserKey = 'cookies_browser';
  static const String _filenameTemplateKey = 'filename_template';
  static const String _organizeByPlaylistKey = 'organize_by_playlist';

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeModeKey, mode.index);
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_themeModeKey);
    if (index == null) return ThemeMode.system;
    return ThemeMode.values[index];
  }

  Future<void> saveDownloadPath(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_downloadPathKey, path);
  }

  Future<String?> loadDownloadPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_downloadPathKey);
  }

  Future<void> saveAutoAnalyzeClipboard(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoAnalyzeClipboardKey, value);
  }

  Future<bool> loadAutoAnalyzeClipboard() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoAnalyzeClipboardKey) ?? false;
  }

  Future<void> saveThemeName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeNameKey, name);
  }

  Future<String> loadThemeName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeNameKey) ?? 'default';
  }

  Future<void> saveMaxConcurrentDownloads(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxConcurrentDownloadsKey, value);
  }

  Future<int> loadMaxConcurrentDownloads() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_maxConcurrentDownloadsKey) ?? 1;
  }

  Future<void> savePreferredAudioFormat(String format) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_preferredAudioFormatKey, format);
  }

  Future<String> loadPreferredAudioFormat() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_preferredAudioFormatKey) ?? 'mp3';
  }

  Future<void> saveAudioBitrate(String bitrate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_audioBitrateKey, bitrate);
  }

  Future<String> loadAudioBitrate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_audioBitrateKey) ?? '192k';
  }

  Future<void> saveCookiesBrowser(String? browser) async {
    final prefs = await SharedPreferences.getInstance();
    if (browser == null) {
      await prefs.remove(_cookiesBrowserKey);
    } else {
      await prefs.setString(_cookiesBrowserKey, browser);
    }
  }

  Future<String?> loadCookiesBrowser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_cookiesBrowserKey);
  }

  Future<void> saveFilenameTemplate(String template) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_filenameTemplateKey, template);
  }

  Future<String> loadFilenameTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_filenameTemplateKey) ?? '%(title)s.%(ext)s';
  }

  Future<void> saveOrganizeByPlaylist(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_organizeByPlaylistKey, value);
  }

  Future<bool> loadOrganizeByPlaylist() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_organizeByPlaylistKey) ?? false;
  }
}
