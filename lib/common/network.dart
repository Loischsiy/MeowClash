import 'dart:io';

({String address, bool blocked}) resolveExternalController({
  required String requested,
  required String fallback,
  required bool subscription,
  required bool overrideNetworkSettings,
}) {
  if (requested.isEmpty) return (address: fallback, blocked: false);
  if (!subscription) return (address: requested, blocked: false);

  // Never resolve a subscription-supplied hostname or bind a wildcard.
  final local = RegExp(r'^(127\.0\.0\.1|\[::1\]|localhost):([0-9]{1,5})$')
      .firstMatch(requested);
  final port = local == null ? 0 : int.parse(local[2]!);
  if (port < 1 || port > 65535) return (address: fallback, blocked: true);
  final address = requested.replaceFirst('localhost:', '127.0.0.1:');
  return (
    address: overrideNetworkSettings ? fallback : address,
    blocked: false
  );
}

extension NetworkInterfaceExt on NetworkInterface {
  bool get isWifi {
    final nameLowCase = name.toLowerCase();
    if (nameLowCase.contains('wlan') ||
        nameLowCase.contains('wi-fi') ||
        nameLowCase == 'en0' ||
        nameLowCase == 'eth0') {
      return true;
    }

    return false;
  }

  bool get includesIPv4 => addresses.any((addr) => addr.isIPv4);
}

extension InternetAddressExt on InternetAddress {
  bool get isIPv4 => type == InternetAddressType.IPv4;
}
