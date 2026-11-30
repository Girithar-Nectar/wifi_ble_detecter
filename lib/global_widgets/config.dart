// config.dart
//
// Registered beacons/access-points used to be hardcoded source constants.
// They're now a runtime-configurable registry (persisted via
// shared_preferences, falling back to the defaults below) so a location
// identifier can be added/changed without shipping a new build.
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String _bleRegistryPrefsKey = 'registered_ble_beacons';
  static const String _wifiRegistryPrefsKey = 'registered_wifi_access_points';

  static const Map<String, String> defaultAllowedBleMacAddresses = {
    'd0:5f:64:52:05:e1': 'Nectar BLE 1',
    'd0:5f:64:52:05:e2': 'Nectar BLE 2',
  };

  static const Map<String, String> defaultAllowedWifiBssids = {
    '3c:64:cf:a6:2b:d0': 'Nectar WiFi 1',
    '3c:64:cf:a6:2b:ce': 'Nectar WiFi 2',
    '3c:64:cf:a6:31:6e': 'Nectar WiFi 3',
    '3c:64:cf:a6:31:70': 'Nectar WiFi 4',
    '3c:64:cf:a5:fc:48': 'Nectar WiFi 5',
    '3c:64:cf:a5:fc:46': 'Nectar WiFi 6',
  };

  static Map<String, String> _allowedBleMacAddresses =
      Map.of(defaultAllowedBleMacAddresses);
  static Map<String, String> _allowedWifiBssids =
      Map.of(defaultAllowedWifiBssids);
  static bool _registryLoaded = false;

  /// Registered BLE beacon MAC -> friendly name. Loaded from
  /// [loadRegistry] if available, otherwise the defaults above.
  static Map<String, String> get allowedBleMacAddresses =>
      Map.unmodifiable(_allowedBleMacAddresses);

  /// Registered Wi-Fi access-point BSSID -> friendly name.
  static Map<String, String> get allowedWifiBssids =>
      Map.unmodifiable(_allowedWifiBssids);

  /// Loads the persisted registry, if any. Safe to call multiple times.
  static Future<void> loadRegistry() async {
    if (_registryLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final bleJson = prefs.getString(_bleRegistryPrefsKey);
      if (bleJson != null && bleJson.isNotEmpty) {
        _allowedBleMacAddresses = Map<String, String>.from(jsonDecode(bleJson));
      }
      final wifiJson = prefs.getString(_wifiRegistryPrefsKey);
      if (wifiJson != null && wifiJson.isNotEmpty) {
        _allowedWifiBssids = Map<String, String>.from(jsonDecode(wifiJson));
      }
    } catch (_) {
      // Fall back to defaults already in place.
    } finally {
      _registryLoaded = true;
    }
  }

  static Future<void> setAllowedBleMacAddresses(
    Map<String, String> macToName,
  ) async {
    _allowedBleMacAddresses = Map.of(macToName);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bleRegistryPrefsKey, jsonEncode(_allowedBleMacAddresses));
  }

  static Future<void> setAllowedWifiBssids(
    Map<String, String> bssidToName,
  ) async {
    _allowedWifiBssids = Map.of(bssidToName);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_wifiRegistryPrefsKey, jsonEncode(_allowedWifiBssids));
  }

  /// Registered site location — used as the attendance location fallback
  /// when GPS is unavailable but a registered anchor is detected nearby.
  static const double siteLatitude = 10.999052;
  static const double siteLongitude = 76.985916;

  // Signal/distance tuning — adjust per deployment environment.
  static const Duration scanTimeout = Duration(seconds: 8);
  static const double rangeThreshold = 10.0; // meters considered "in range"
  static const int txPower = -59; // calibrated RSSI @ 1m for the registered BLE beacons
  static const double pathLossExponent = 2.0; // environment-dependent attenuation factor
  static const int minRssi = -100;
  static const int maxRssi = -30;
  static const double maxRange = 100.0;
  static const Duration scanInterval = Duration(seconds: 8);
}
