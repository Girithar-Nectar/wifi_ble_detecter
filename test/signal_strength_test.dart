import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_ble_detector/services/bluetooth_service.dart';
import 'package:wifi_ble_detector/services/wifi_service.dart';

void main() {
  group('BluetoothService signal/range descriptions', () {
    test('getSignalStrengthDescription buckets RSSI correctly', () {
      expect(BluetoothService.getSignalStrengthDescription(-40), 'Excellent');
      expect(BluetoothService.getSignalStrengthDescription(-55), 'Good');
      expect(BluetoothService.getSignalStrengthDescription(-65), 'Fair');
      expect(BluetoothService.getSignalStrengthDescription(-75), 'Poor');
      expect(BluetoothService.getSignalStrengthDescription(-95), 'Very Poor');
    });

    test('getRangeDescription reports in/out of range', () {
      expect(BluetoothService.getRangeDescription(3.0), contains('In Range'));
      expect(BluetoothService.getRangeDescription(50.0), 'Out of Range');
    });
  });

  group('WifiService signal/range descriptions', () {
    test('getSignalStrengthDescription buckets RSSI correctly', () {
      expect(WifiService.getSignalStrengthDescription(-45), 'Excellent');
      expect(WifiService.getSignalStrengthDescription(-58), 'Good');
      expect(WifiService.getSignalStrengthDescription(-63), 'Fair');
      expect(WifiService.getSignalStrengthDescription(-72), 'Poor');
      expect(WifiService.getSignalStrengthDescription(-90), 'Very Poor');
    });

    test('getRangeDescription buckets distance correctly', () {
      expect(WifiService.getRangeDescription(1.0), contains('Immediate'));
      expect(WifiService.getRangeDescription(3.0), contains('Very Close'));
      expect(WifiService.getRangeDescription(8.0), contains('Close'));
      expect(WifiService.getRangeDescription(50.0), contains('Out of Range'));
    });
  });

  group('ConnectedNetworkInfo', () {
    test('isConnected is false without an SSID', () {
      const info = ConnectedNetworkInfo();
      expect(info.isConnected, isFalse);
    });

    test('isConnected is true with a non-empty SSID', () {
      const info = ConnectedNetworkInfo(ssid: 'Office-WiFi', bssid: 'aa:bb:cc:dd:ee:ff', rssi: -50);
      expect(info.isConnected, isTrue);
    });
  });
}
