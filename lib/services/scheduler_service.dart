import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/video_item.dart';

class ScheduledTask {
  final String id;
  final List<VideoItem> videos;
  final DateTime scheduledTime;
  Timer? timer;

  ScheduledTask({
    required this.id,
    required this.videos,
    required this.scheduledTime,
  });

  String get formattedTime => DateFormat('HH:mm').format(scheduledTime);
  String get formattedDate => DateFormat('dd/MM/yyyy').format(scheduledTime);
}

class SchedulerService with ChangeNotifier {
  final List<ScheduledTask> _tasks = [];
  List<ScheduledTask> get tasks => _tasks;

  void scheduleTask({
    required List<VideoItem> videos,
    required DateTime scheduledTime,
    required VoidCallback onTrigger,
  }) {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final task = ScheduledTask(
      id: id,
      videos: List.from(videos),
      scheduledTime: scheduledTime,
    );

    final now = DateTime.now();
    final delay = scheduledTime.difference(now);

    if (delay.isNegative) {
      // Si déjà passé, on lance maintenant ou on ignore ? 
      // Ici on ignore pour éviter un lancement immédiat imprévu
      return;
    }

    task.timer = Timer(delay, () {
      _tasks.removeWhere((t) => t.id == id);
      onTrigger();
      notifyListeners();
    });

    _tasks.add(task);
    notifyListeners();
  }

  void cancelTask(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      _tasks[index].timer?.cancel();
      _tasks.removeAt(index);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final task in _tasks) {
      task.timer?.cancel();
    }
    super.dispose();
  }
}
