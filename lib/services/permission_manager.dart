// permission_manager.dart
//
// Single, reusable source of truth for the permission checks/requests this
// package needs. BluetoothService, WifiService and BackgroundService all
// delegate here instead of each keeping their own copy of permission_handler
// calls.
import 'package:permission_handler/permission_handler.dart';
import 'dart:io' show Platform;
import '../helper/logger.dart';

enum AppPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  unsupported,
}

AppPermissionStatus _mapStatus(PermissionStatus status) {
  if (status.isGranted || status.isLimited) return AppPermissionStatus.granted;
  if (status.isPermanentlyDenied) return AppPermissionStatus.permanentlyDenied;
  if (status.isRestricted) return AppPermissionStatus.restricted;
  return AppPermissionStatus.denied;
}

class PermissionManager {
  static bool _isRequestingBluetooth = false;
  static bool _isRequestingLocation = false;

  /// Permissions BLE scanning needs on the current platform.
  ///
  /// Android's BLUETOOTH_SCAN is declared `neverForLocation` in the host
  /// app's manifest (we only use scan results for proximity, never to
  /// derive position), so it does not need location permission/services at
  /// all — requiring `locationWhenInUse` here would wrongly tie BLE scanning
  /// to location being granted/enabled when the OS itself doesn't require
  /// that pairing anymore.
  static List<Permission> get _bluetoothPermissions => Platform.isAndroid
      ? const [
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ]
      : const [Permission.bluetooth];

  static Future<AppPermissionStatus> bluetoothPermissionStatus() async {
    try {
      final statuses = await Future.wait(
        _bluetoothPermissions.map((p) => p.status),
      );
      if (statuses.any((s) => s.isPermanentlyDenied)) {
        return AppPermissionStatus.permanentlyDenied;
      }
      if (statuses.any((s) => s.isRestricted)) {
        return AppPermissionStatus.restricted;
      }
      return statuses.every((s) => s.isGranted || s.isLimited)
          ? AppPermissionStatus.granted
          : AppPermissionStatus.denied;
    } catch (e) {
      logger.e('Error checking Bluetooth permissions: $e');
      return AppPermissionStatus.denied;
    }
  }

  static Future<AppPermissionStatus> requestBluetoothPermissions() async {
    if (_isRequestingBluetooth) return bluetoothPermissionStatus();
    _isRequestingBluetooth = true;
    try {
      final statuses = await _bluetoothPermissions.request();
      logger.i('Bluetooth permissions after request: $statuses');
      if (statuses.values.any((s) => s.isPermanentlyDenied)) {
        return AppPermissionStatus.permanentlyDenied;
      }
      return statuses.values.every((s) => s.isGranted || s.isLimited)
          ? AppPermissionStatus.granted
          : AppPermissionStatus.denied;
    } catch (e) {
      logger.e('Error requesting Bluetooth permissions: $e');
      return AppPermissionStatus.denied;
    } finally {
      _isRequestingBluetooth = false;
    }
  }

  static Future<AppPermissionStatus> locationPermissionStatus() async {
    try {
      return _mapStatus(await Permission.locationWhenInUse.status);
    } catch (e) {
      logger.e('Error checking location permission: $e');
      return AppPermissionStatus.denied;
    }
  }

  static Future<AppPermissionStatus> requestLocationPermission() async {
    if (_isRequestingLocation) return locationPermissionStatus();
    _isRequestingLocation = true;
    try {
      final status = await Permission.locationWhenInUse.request();
      logger.i('Location permission after request: $status');
      return _mapStatus(status);
    } catch (e) {
      logger.e('Error requesting location permission: $e');
      return AppPermissionStatus.denied;
    } finally {
      _isRequestingLocation = false;
    }
  }

  static Future<bool> openSettings() => openAppSettings();
}
