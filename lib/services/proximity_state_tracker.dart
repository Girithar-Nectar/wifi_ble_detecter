// proximity_state_tracker.dart
//
// Reusable entered/exited proximity tracking, extracted so both the
// background Workmanager task and any live UI (e.g. a testing screen) can
// share the same confirmation-window logic instead of re-implementing it.
//
// A raw RSSI reading is noisy, so a device is only confirmed "entered" after
// [minConsecutiveDetections] in-range readings in a row, and only confirmed
// "exited" after it hasn't been seen in-range for [confirmationWindow].
import 'dart:convert';
import '../models/device_model.dart';

enum ProximityEventType { entered, exited }

class ProximityEvent {
  final String deviceKey;
  final DeviceModel device;
  final ProximityEventType type;
  final DateTime timestamp;

  ProximityEvent({
    required this.deviceKey,
    required this.device,
    required this.type,
    required this.timestamp,
  });
}

class _TrackedDevice {
  int consecutiveInRange = 0;
  bool confirmedInRange = false;
  DateTime? lastInRangeAt;

  _TrackedDevice();

  Map<String, dynamic> toJson() => {
        'consecutiveInRange': consecutiveInRange,
        'confirmedInRange': confirmedInRange,
        'lastInRangeAt': lastInRangeAt?.toIso8601String(),
      };

  factory _TrackedDevice.fromJson(Map<String, dynamic> json) {
    final tracked = _TrackedDevice();
    tracked.consecutiveInRange = json['consecutiveInRange'] as int? ?? 0;
    tracked.confirmedInRange = json['confirmedInRange'] as bool? ?? false;
    final lastInRangeAt = json['lastInRangeAt'] as String?;
    tracked.lastInRangeAt = lastInRangeAt != null ? DateTime.parse(lastInRangeAt) : null;
    return tracked;
  }
}

class ProximityStateTracker {
  final int minConsecutiveDetections;
  final Duration confirmationWindow;
  final Map<String, _TrackedDevice> _tracked = {};

  ProximityStateTracker({
    this.minConsecutiveDetections = 2,
    this.confirmationWindow = const Duration(minutes: 10),
  });

  static String keyFor(DeviceModel device) => '${device.id}_${device.type}';

  /// Feed the latest batch of raw detections (devices currently seen in a
  /// single scan pass). Returns the entered/exited events this batch
  /// confirms, if any.
  List<ProximityEvent> update(List<DeviceModel> currentlyDetected) {
    final events = <ProximityEvent>[];
    final now = DateTime.now();
    final seenKeys = <String>{};

    for (final device in currentlyDetected) {
      final key = keyFor(device);
      seenKeys.add(key);
      final tracked = _tracked.putIfAbsent(key, () => _TrackedDevice());

      if (device.isInRange) {
        tracked.consecutiveInRange++;
        tracked.lastInRangeAt = now;
        if (!tracked.confirmedInRange &&
            tracked.consecutiveInRange >= minConsecutiveDetections) {
          tracked.confirmedInRange = true;
          events.add(ProximityEvent(
            deviceKey: key,
            device: device,
            type: ProximityEventType.entered,
            timestamp: now,
          ));
        }
      } else {
        tracked.consecutiveInRange = 0;
      }
    }

    // Anything previously confirmed in-range but absent from this batch (or
    // now out of range long enough) without a fresh in-range sighting exits
    // once the confirmation window elapses.
    for (final entry in _tracked.entries) {
      final key = entry.key;
      final tracked = entry.value;
      if (!tracked.confirmedInRange) continue;
      final lastSeen = tracked.lastInRangeAt;
      final stillFresh =
          lastSeen != null && now.difference(lastSeen) < confirmationWindow;
      if (!stillFresh) {
        tracked.confirmedInRange = false;
        tracked.consecutiveInRange = 0;
        final lastKnown = currentlyDetected.firstWhere(
          (d) => keyFor(d) == key,
          orElse: () => DeviceModel.defaultDevice(key, key),
        );
        events.add(ProximityEvent(
          deviceKey: key,
          device: lastKnown,
          type: ProximityEventType.exited,
          timestamp: now,
        ));
      }
    }

    return events;
  }

  bool isConfirmedInRange(String deviceKey) =>
      _tracked[deviceKey]?.confirmedInRange ?? false;

  void reset() => _tracked.clear();

  /// Persists tracker state across process boundaries (e.g. separate
  /// Workmanager background-task invocations run in their own isolate with
  /// no shared memory between runs).
  String toJson() => jsonEncode(_tracked.map((k, v) => MapEntry(k, v.toJson())));

  void restoreFromJson(String? json) {
    if (json == null || json.isEmpty) return;
    try {
      final decoded = jsonDecode(json) as Map<String, dynamic>;
      _tracked
        ..clear()
        ..addEntries(
          decoded.entries.map(
            (e) => MapEntry(e.key, _TrackedDevice.fromJson(e.value as Map<String, dynamic>)),
          ),
        );
    } catch (_) {
      // Corrupt/old-format state — start fresh rather than throwing.
    }
  }
}
