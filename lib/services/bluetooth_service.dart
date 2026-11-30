import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' hide BluetoothService;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fbp show BluetoothService;
import '../global_widgets/config.dart';
import '../models/device_model.dart';
import '../helper/logger.dart';
import 'permission_manager.dart';

class BluetoothService {
  static StreamSubscription<List<ScanResult>>? _scanResultsSubscription;

  static Future<bool> isBluetoothEnabled() async {
    try {
      final adapterState = await FlutterBluePlus.adapterState.first;
      return adapterState == BluetoothAdapterState.on;
    } catch (e) {
      logger.e('Error checking Bluetooth state: $e');
      return false;
    }
  }

  static double _calculateDistance(int rssi) {
    if (rssi >= AppConfig.minRssi && rssi <= AppConfig.maxRssi && rssi > -80) {
      final distance =
      math.pow(10, (AppConfig.txPower - rssi) / (10 * AppConfig.pathLossExponent)).toDouble();
      return distance.clamp(0.1, AppConfig.rangeThreshold);
    }
    return AppConfig.rangeThreshold + 1; // Indicate out of range
  }

  static bool _isInRange(int rssi) {
    return _calculateDistance(rssi) <= AppConfig.rangeThreshold && rssi > -80;
  }

  static Future<List<DeviceModel>> scanBluetoothDevices() async {
    List<DeviceModel> devices = [];

    if (!await FlutterBluePlus.isSupported) {
      logger.e('Bluetooth not supported on this device');
      return devices;
    }

    var permissionStatus = await PermissionManager.bluetoothPermissionStatus();
    if (permissionStatus != AppPermissionStatus.granted) {
      permissionStatus = await PermissionManager.requestBluetoothPermissions();
      if (permissionStatus != AppPermissionStatus.granted) {
        logger.e('Bluetooth permissions denied');
        return devices;
      }
    }

    final adapterState = await FlutterBluePlus.adapterState.first;
    if (adapterState != BluetoothAdapterState.on) {
      logger.i('Bluetooth is off. Prompting user.');
      return devices;
    }

    try {
      await stopScan();
      await FlutterBluePlus.startScan(
        timeout: AppConfig.scanTimeout,

        androidScanMode: AndroidScanMode.lowLatency, // Changed to lowLatency for better detection
        continuousUpdates: true,
        // The manifest declares BLUETOOTH_SCAN as neverForLocation (we only
        // use scan results for proximity, never position), so this plugin
        // check — which would otherwise refuse to scan whenever the
        // device's Location Services toggle is off — is unnecessary and
        // was the actual reason BLE detection stopped working with GPS off.
        androidCheckLocationServices: false,
        androidUsesFineLocation: false,
      );

      _scanResultsSubscription = FlutterBluePlus.scanResults.listen((results) {
        for (var result in results) {
          final mac = result.device.remoteId.toString().toLowerCase();
          if (result.rssi == 0 || !AppConfig.allowedBleMacAddresses.containsKey(mac)) {
            continue;
          }

          final deviceName = AppConfig.allowedBleMacAddresses[mac]!;
          final distance = _calculateDistance(result.rssi);
          final isInRange = _isInRange(result.rssi);
          final deviceModel = DeviceModel(
            id: mac,
            name: deviceName,
            type: 'ble_device',
            distance: distance,
            rssi: result.rssi,
            macAddress: mac,
            lastDetected: DateTime.now(),
            lastSeen: DateTime.now(),
            isInRange: isInRange,
            uuid: result.advertisementData.serviceUuids.map((guid) => guid.toString().toLowerCase()).toList(),
          );

          final existingIndex = devices.indexWhere((d) => d.id == mac);
          if (existingIndex >= 0) {
            devices[existingIndex] = deviceModel;
          } else {
            devices.add(deviceModel);
          }
        }
      });

      await Future.delayed(AppConfig.scanTimeout);
      logger.i('BLE scan completed. Found ${devices.length} devices');
    } catch (e) {
      logger.e('Error scanning BLE devices: $e');
    } finally {
      await stopScan();
    }

    return devices;
  }

  /// Cancels any in-flight scan and its results subscription. Safe to call
  /// even when nothing is scanning.
  static Future<void> stopScan() async {
    try {
      await _scanResultsSubscription?.cancel();
      _scanResultsSubscription = null;
      if (FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.stopScan();
      }
    } catch (e) {
      logger.e('Error stopping BLE scan: $e');
    }
  }

  static Stream<List<DeviceModel>> startBluetoothScanning() {
    return Stream.periodic(AppConfig.scanInterval, (_) => null).asyncMap((_) async {
      return await scanBluetoothDevices();
    });
  }

  /// Connects to [device] with a timeout, guarding against hanging forever
  /// when a device goes out of range mid-connect.
  static Future<BluetoothDevice?> connect(
    DeviceModel device, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final bluetoothDevice = BluetoothDevice.fromId(device.id);
      await bluetoothDevice.connect(timeout: timeout);
      logger.i('Connected to ${device.name} (${device.id})');
      return bluetoothDevice;
    } catch (e) {
      logger.e('Error connecting to ${device.name}: $e');
      return null;
    }
  }

  static Future<void> disconnect(BluetoothDevice device) async {
    try {
      await device.disconnect();
      logger.i('Disconnected from ${device.remoteId}');
    } catch (e) {
      logger.e('Error disconnecting from ${device.remoteId}: $e');
    }
  }

  static Future<List<fbp.BluetoothService>> discoverServices(
    BluetoothDevice device,
  ) async {
    try {
      return await device.discoverServices();
    } catch (e) {
      logger.e('Error discovering services for ${device.remoteId}: $e');
      return [];
    }
  }

  static Future<List<int>?> readCharacteristic(
    BluetoothCharacteristic characteristic,
  ) async {
    try {
      if (!characteristic.properties.read) {
        logger.w('Characteristic ${characteristic.uuid} is not readable');
        return null;
      }
      return await characteristic.read();
    } catch (e) {
      logger.e('Error reading characteristic ${characteristic.uuid}: $e');
      return null;
    }
  }

  static Future<Stream<List<int>>?> subscribeToNotifications(
    BluetoothCharacteristic characteristic,
  ) async {
    try {
      if (!characteristic.properties.notify &&
          !characteristic.properties.indicate) {
        logger.w('Characteristic ${characteristic.uuid} has no notify/indicate property');
        return null;
      }
      await characteristic.setNotifyValue(true);
      return characteristic.onValueReceived;
    } catch (e) {
      logger.e('Error subscribing to characteristic ${characteristic.uuid}: $e');
      return null;
    }
  }

  static String getSignalStrengthDescription(int rssi) {
    if (rssi >= -50) return 'Excellent';
    if (rssi >= -60) return 'Good';
    if (rssi >= -70) return 'Fair';
    if (rssi >= -80) return 'Poor';
    return 'Very Poor';
  }

  static String getRangeDescription(double distance) {
    if (distance <= AppConfig.rangeThreshold) return 'In Range (${distance.toStringAsFixed(1)}m)';
    return 'Out of Range';
  }
}