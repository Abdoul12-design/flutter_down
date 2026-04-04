import 'package:flutter/material.dart';
import '../services/settings_service.dart';

class SettingsProvider with ChangeNotifier {
  final SettingsService _settingsService = SettingsService();

  ThemeMode _themeMode = ThemeMode.dark; // Default to dark as requested in aesthetics
  String? _downloadPath;
  bool _autoAnalyzeClipboard = false;
  String _themeName = 'default';
  int _maxConcurrentDownloads = 1;
  String _preferredAudioFormat = 'mp3';
  String _audioBitrate = '192k';
  String? _cookiesBrowser;
  String _filenameTemplate = '%(title)s.%(ext)s';
  bool _organizeByPlaylist = false;

  ThemeMode get themeMode => _themeMode;
  String? get downloadPath => _downloadPath;
  bool get autoAnalyzeClipboard => _autoAnalyzeClipboard;
  String get themeName => _themeName;
  int get maxConcurrentDownloads => _maxConcurrentDownloads;
  String get preferredAudioFormat => _preferredAudioFormat;
  String get audioBitrate => _audioBitrate;
  String? get cookiesBrowser => _cookiesBrowser;
  String get filenameTemplate => _filenameTemplate;
  bool get organizeByPlaylist => _organizeByPlaylist;

  Future<void> loadSettings() async {
    _themeMode = await _settingsService.loadThemeMode();
    _downloadPath = await _settingsService.loadDownloadPath();
    _autoAnalyzeClipboard = await _settingsService.loadAutoAnalyzeClipboard();
    _themeName = await _settingsService.loadThemeName();
    _maxConcurrentDownloads = await _settingsService.loadMaxConcurrentDownloads();
    _preferredAudioFormat = await _settingsService.loadPreferredAudioFormat();
    _audioBitrate = await _settingsService.loadAudioBitrate();
    _cookiesBrowser = await _settingsService.loadCookiesBrowser();
    _filenameTemplate = await _settingsService.loadFilenameTemplate();
    _organizeByPlaylist = await _settingsService.loadOrganizeByPlaylist();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _settingsService.saveThemeMode(mode);
    notifyListeners();
  }

  Future<void> setDownloadPath(String path) async {
    _downloadPath = path;
    await _settingsService.saveDownloadPath(path);
    notifyListeners();
  }

  Future<void> setAutoAnalyzeClipboard(bool value) async {
    _autoAnalyzeClipboard = value;
    await _settingsService.saveAutoAnalyzeClipboard(value);
    notifyListeners();
  }

  Future<void> setThemeName(String name) async {
    _themeName = name;
    await _settingsService.saveThemeName(name);
    notifyListeners();
  }

  Future<void> setMaxConcurrentDownloads(int value) async {
    _maxConcurrentDownloads = value;
    await _settingsService.saveMaxConcurrentDownloads(value);
    notifyListeners();
  }

  Future<void> setPreferredAudioFormat(String format) async {
    _preferredAudioFormat = format;
    await _settingsService.savePreferredAudioFormat(format);
    notifyListeners();
  }

  Future<void> setAudioBitrate(String bitrate) async {
    _audioBitrate = bitrate;
    await _settingsService.saveAudioBitrate(bitrate);
    notifyListeners();
  }

  Future<void> setCookiesBrowser(String? browser) async {
    _cookiesBrowser = browser;
    await _settingsService.saveCookiesBrowser(browser);
    notifyListeners();
  }

  Future<void> setFilenameTemplate(String template) async {
    _filenameTemplate = template;
    await _settingsService.saveFilenameTemplate(template);
    notifyListeners();
  }

  Future<void> setOrganizeByPlaylist(bool value) async {
    _organizeByPlaylist = value;
    await _settingsService.saveOrganizeByPlaylist(value);
    notifyListeners();
  }
}
