import 'package:flutter_test/flutter_test.dart';
import 'package:meowclash/common/network.dart';

void main() {
  test('a subscription cannot expose the controller to the network', () {
    for (final address in [
      ':9090',
      '0.0.0.0:9090',
      '[::]:9090',
      '192.168.1.5:9090',
      'host:9090',
      '127.0.0.1:9090@host:9090',
      '127.0.0.1:99999',
    ]) {
      final result = resolveExternalController(
        requested: address,
        fallback: '',
        subscription: true,
        overrideNetworkSettings: false,
      );
      expect(result, (address: '', blocked: true), reason: address);
    }
  });

  test(
      'keeps local profiles and loopback ports, respecting subscription overrides',
      () {
    for (final address in [
      '127.0.0.1:9091',
      '[::1]:9091',
      '192.168.1.5:9090'
    ]) {
      final result = resolveExternalController(
        requested: address,
        fallback: '',
        subscription: !address.startsWith('192.'),
        overrideNetworkSettings: false,
      );
      expect(result, (address: address, blocked: false));
    }
    expect(
        resolveExternalController(
          requested: '127.0.0.1:9091',
          fallback: '',
          subscription: true,
          overrideNetworkSettings: true,
        ),
        (address: '', blocked: false));
  });
}
