import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/downloader_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _pickDownloadPath(BuildContext context) async {
    final String? selectedDirectory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choisir le dossier de téléchargement',
      lockParentWindow: true,
    );

    if (selectedDirectory != null) {
      // ignore: use_build_context_synchronously
      if (context.mounted) {
        await context.read<SettingsProvider>().setDownloadPath(selectedDirectory);
      }
    }
  }

  Future<void> _updateYtDlp(BuildContext context) async {
    final downloader = DownloaderService();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Vérification des mises à jour...')),
    );
    
    final result = await downloader.updateYtDlp();
    
    if (context.mounted) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mise à jour yt-dlp'),
          content: Text(result),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Paramètres'),
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Text('Apparence', style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
          ),
                    RadioGroup<ThemeMode>(
            groupValue: settings.themeMode,
            onChanged: (value) => settings.setThemeMode(value!),
            child: const Column(
              children: [
                RadioListTile<ThemeMode>(
                  title: Text('Système'),
                  value: ThemeMode.system,
                ),
                RadioListTile<ThemeMode>(
                  title: Text('Sombre'),
                  value: ThemeMode.dark,
                ),
                RadioListTile<ThemeMode>(
                  title: Text('Clair'),
                  value: ThemeMode.light,
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Text('Palette de couleurs', style: TextStyle(fontSize: 13, color: Colors.grey)),
          ),
          SizedBox(
            height: 70,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildThemeItem(context, 'default', const Color(0xFF00D4FF), 'Cyan', settings),
                _buildThemeItem(context, 'midnight', const Color(0xFF00F5FF), 'Minuit', settings),
                _buildThemeItem(context, 'oled', const Color(0xFF00FF41), 'OLED', settings),
                _buildThemeItem(context, 'purple', const Color(0xFFBD00FF), 'Purple', settings),
              ],
            ),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Téléchargement', style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            title: const Text('Dossier de destination'),
            subtitle: Text(settings.downloadPath ?? 'Par défaut (Téléchargements)'),
            trailing: IconButton(
              icon: const Icon(Icons.folder_open),
              onPressed: () => _pickDownloadPath(context),
            ),
            onTap: () => _pickDownloadPath(context),
          ),
          SwitchListTile(
            title: const Text('Analyse automatique'),
            subtitle: const Text('Analyse les liens dès qu\'ils sont copiés'),
            value: settings.autoAnalyzeClipboard,
            onChanged: settings.setAutoAnalyzeClipboard,
            secondary: const Icon(Icons.content_paste_search),
          ),
          ListTile(
            title: const Text('Modèle de nom de fichier'),
            subtitle: Text(settings.filenameTemplate),
            leading: const Icon(Icons.drive_file_rename_outline),
            onTap: () {
              final controller = TextEditingController(text: settings.filenameTemplate);
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Modèle yt-dlp'),
                  content: TextField(
                    controller: controller,
                    decoration: const InputDecoration(
                      hintText: '%(title)s.%(ext)s',
                      helperText: '%(title)s, %(ext)s, %(uploader)s...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
                    TextButton(
                      onPressed: () {
                        settings.setFilenameTemplate(controller.text);
                        Navigator.pop(context);
                      },
                      child: const Text('Enregistrer'),
                    ),
                  ],
                ),
              );
            },
          ),
          SwitchListTile(
            title: const Text('Organisation par Playlist'),
            subtitle: const Text('Crée des sous-dossiers par titre de playlist'),
            value: settings.organizeByPlaylist,
            onChanged: settings.setOrganizeByPlaylist,
            secondary: const Icon(Icons.folder_copy),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Options Avancées', style: TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            title: const Text('Téléchargements simultanés'),
            subtitle: Text('${settings.maxConcurrentDownloads} maximum'),
            trailing: SizedBox(
              width: 150,
              child: Slider(
                value: settings.maxConcurrentDownloads.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                label: settings.maxConcurrentDownloads.toString(),
                onChanged: (value) => settings.setMaxConcurrentDownloads(value.toInt()),
              ),
            ),
          ),
          ListTile(
            title: const Text('Format audio par défaut'),
            subtitle: Text(settings.preferredAudioFormat.toUpperCase()),
            trailing: DropdownButton<String>(
              value: settings.preferredAudioFormat,
              onChanged: (value) => settings.setPreferredAudioFormat(value!),
              items: ['mp3', 'm4a', 'wav', 'flac', 'opus']
                  .map((f) => DropdownMenuItem(value: f, child: Text(f.toUpperCase())))
                  .toList(),
            ),
          ),
          ListTile(
            title: const Text('Qualité audio (Bitrate)'),
            subtitle: Text(settings.audioBitrate),
            trailing: DropdownButton<String>(
              value: settings.audioBitrate,
              onChanged: (value) => settings.setAudioBitrate(value!),
              items: ['128k', '192k', '256k', '320k']
                  .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                  .toList(),
            ),
          ),
          ListTile(
            title: const Text('Cookies Navigateur'),
            subtitle: const Text('Bêta - Pour vidéos privées/premium'),
            trailing: DropdownButton<String?>(
              value: settings.cookiesBrowser,
              onChanged: settings.setCookiesBrowser,
              items: [
                const DropdownMenuItem(value: null, child: Text("Aucun")),
                const DropdownMenuItem(value: 'chrome', child: Text("Chrome")),
                const DropdownMenuItem(value: 'firefox', child: Text("Firefox")),
                const DropdownMenuItem(value: 'edge', child: Text("Edge")),
                const DropdownMenuItem(value: 'opera', child: Text("Opera")),
                const DropdownMenuItem(value: 'brave', child: Text("Brave")),
                const DropdownMenuItem(value: 'chromium', child: Text("Chromium")),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            title: const Text('Mise à jour yt-dlp'),
            subtitle: const Text('Vérifier et installer la dernière version'),
            trailing: const Icon(Icons.update),
            onTap: () => _updateYtDlp(context),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildThemeItem(BuildContext context, String name, Color color, String label, SettingsProvider settings) {
    final isSelected = settings.themeName == name;
    return GestureDetector(
      onTap: () => settings.setThemeName(name),
      child: Container(
        margin: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: isSelected ? Border.all(color: Colors.white, width: 3) : null,
                boxShadow: isSelected ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 10)] : null,
              ),
              child: isSelected ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
            ),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 10, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      ),
    );
  }
}
