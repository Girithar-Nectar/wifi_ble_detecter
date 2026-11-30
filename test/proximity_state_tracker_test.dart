import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_ble_detector/models/device_model.dart';
import 'package:wifi_ble_detector/services/proximity_state_tracker.dart';

DeviceModel _device({required String id, required bool isInRange, double distance = 2.0}) {
  return DeviceModel(
    id: id,
    name: 'Test Device',
    type: 'ble_device',
    distance: distance,
    rssi: isInRange ? -55 : -90,
    lastSeen: DateTime.now(),
    lastDetected: DateTime.now(),
    isInRange: isInRange,
  );
}

void main() {
  group('ProximityStateTracker', () {
    test('does not confirm entered on a single in-range reading', () {
      final tracker = ProximityStateTracker(minConsecutiveDetections: 2);
      final events = tracker.update([_device(id: 'a', isInRange: true)]);
      expect(events, isEmpty);
    });

    test('confirms entered after minConsecutiveDetections in-range readings', () {
      final tracker = ProximityStateTracker(minConsecutiveDetections: 2);
      tracker.update([_device(id: 'a', isInRange: true)]);
      final events = tracker.update([_device(id: 'a', isInRange: true)]);
      expect(events, hasLength(1));
      expect(events.single.type, ProximityEventType.entered);
      expect(tracker.isConfirmedInRange('a_ble_device'), isTrue);
    });

    test('a single out-of-range reading resets the consecutive count', () {
      final tracker = ProximityStateTracker(minConsecutiveDetections: 2);
      tracker.update([_device(id: 'a', isInRange: true)]);
      tracker.update([_device(id: 'a', isInRange: false)]);
      final events = tracker.update([_device(id: 'a', isInRange: true)]);
      expect(events, isEmpty); // only 1 consecutive in-range reading again
    });

    test('confirms exited once the confirmation window elapses with no in-range sighting', () async {
      final tracker = ProximityStateTracker(
        minConsecutiveDetections: 1,
        confirmationWindow: const Duration(milliseconds: 1),
      );
      tracker.update([_device(id: 'a', isInRange: true)]);
      expect(tracker.isConfirmedInRange('a_ble_device'), isTrue);

      // Let the confirmation window elapse, then feed a batch without the
      // device at all (it's gone from the latest scan).
      await Future.delayed(const Duration(milliseconds: 5));
      final events = tracker.update([_device(id: 'b', isInRange: true)]);
      expect(events.any((e) => e.deviceKey == 'a_ble_device' && e.type == ProximityEventType.exited), isTrue);
    });

    test('toJson/restoreFromJson round-trips tracker state', () {
      final tracker = ProximityStateTracker(minConsecutiveDetections: 2);
      tracker.update([_device(id: 'a', isInRange: true)]);
      tracker.update([_device(id: 'a', isInRange: true)]);
      expect(tracker.isConfirmedInRange('a_ble_device'), isTrue);

      final restored = ProximityStateTracker(minConsecutiveDetections: 2);
      restored.restoreFromJson(tracker.toJson());
      expect(restored.isConfirmedInRange('a_ble_device'), isTrue);
    });

    test('restoreFromJson tolerates null/empty/corrupt input', () {
      final tracker = ProximityStateTracker();
      expect(() => tracker.restoreFromJson(null), returnsNormally);
      expect(() => tracker.restoreFromJson(''), returnsNormally);
      expect(() => tracker.restoreFromJson('not json'), returnsNormally);
    });
  });
}
