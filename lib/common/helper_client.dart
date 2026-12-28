import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

class HelperAuthException implements Exception {
  const HelperAuthException();
}

/// Keep the service credential off profile requests, proxies and redirects.
class HelperClient {
  HelperClient(this._tokenFile, this._port) {
    _dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
    );
  }

  final File _tokenFile;
  final int _port;
  final _dio = Dio(BaseOptions(
    followRedirects: false,
    responseType: ResponseType.plain,
  ));

  Future<String> _readToken() async {
    try {
      final token = await _tokenFile.readAsString();
      if (RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(token)) return token;
    } on FileSystemException {
      // No service yet, or the current account cannot read the file.
    } on FormatException {
      // Never include invalid file contents in an error.
    }
    throw const HelperAuthException();
  }

  Future<String> request(String path, int timeoutSeconds,
      {Map<String, Object?>? data}) async {
    final public = path == 'ping' || path == 'recovery';
    final get = public || path == 'logs' || path == 'session';
    // Re-read for each request so restarting a service with a new token works.
    final token = public ? null : await _readToken();
    final response = await _dio
        .requestUri<String>(
          Uri.http('127.0.0.1:$_port', '/$path'),
          data: data,
          options: Options(
            method: get ? 'GET' : 'POST',
            headers: {if (token != null) 'X-MeowClash-Token': token},
            validateStatus: (code) => code == 200 || code == 401 || code == 403,
          ),
        )
        .timeout(Duration(seconds: timeoutSeconds));
    if (response.statusCode != HttpStatus.ok) throw const HelperAuthException();
    return response.data ?? '';
  }
}
