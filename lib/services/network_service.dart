import 'package:network_info_plus/network_info_plus.dart';

class NetworkService {
  NetworkService({NetworkInfo? info}) : _info = info ?? NetworkInfo();

  final NetworkInfo _info;

  /// Best-effort local Wi-Fi IPv4. Returns null if unavailable.
  Future<String?> localIpv4() async {
    final wifi = await _info.getWifiIP();
    if (wifi != null && wifi.isNotEmpty && wifi != '0.0.0.0') {
      return wifi;
    }
    return null;
  }
}
