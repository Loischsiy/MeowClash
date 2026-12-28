import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meowclash/common/helper_client.dart';

void main() {
  test('helper credentials are read per request and stay on loopback',
      () async {
    final directory = await Directory.systemTemp.createTemp('meow-helper-');
    addTearDown(() => directory.delete(recursive: true));
    final token = File('${directory.path}/helper.token');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final client = HelperClient(token, server.port);
    final calls = <(String, String, String?)>[];
    server.listen((request) async {
      final path = request.uri.path;
      calls.add(
          (request.method, path, request.headers.value('X-MeowClash-Token')));
      if (path == '/tun/prepare') {
        expect(jsonDecode(await utf8.decoder.bind(request).join()),
            {'device': 'test'});
      } else if (path == '/session') {
        request.response.statusCode = HttpStatus.forbidden;
      } else if (path == '/logs') {
        await request.response
            .redirect(Uri.http('127.0.0.1:${server.port}', '/other'));
        return;
      }
      if (path == '/ping') request.response.write('ok');
      await request.response.close();
    });

    final authError = throwsA(isA<HelperAuthException>());
    expect(await client.request('ping', 2), 'ok');
    await expectLater(client.request('stop', 2), authError);
    await token.writeAsString('malformed');
    await expectLater(client.request('stop', 2), authError);
    await token.writeAsString('a' * 64);
    await client.request('recovery', 2);
    await client.request('tun/prepare', 2, data: {'device': 'test'});
    await expectLater(client.request('session', 2), authError);
    await token.writeAsString('b' * 64);
    expect(await client.request('stop', 2), isEmpty);
    await expectLater(client.request('logs', 2), throwsA(isA<DioException>()));
    expect(calls, [
      ('GET', '/ping', null),
      ('GET', '/recovery', null),
      ('POST', '/tun/prepare', 'a' * 64),
      ('GET', '/session', 'a' * 64),
      ('POST', '/stop', 'b' * 64),
      ('GET', '/logs', 'b' * 64),
    ]);
  });
}
