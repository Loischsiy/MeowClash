import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/cupertino.dart';
import 'package:meowclash/common/common.dart';
import 'package:meowclash/common/helper_client.dart';
import 'package:meowclash/models/ip_details.dart';
import 'package:meowclash/models/models.dart';
import 'package:meowclash/services/ip_details_service.dart';
import 'package:meowclash/state.dart';
import 'package:path/path.dart' as p;

class Request {
  Request() {
    _dio = Dio(BaseOptions(headers: {"User-Agent": browserUa}));
    _clashDio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 5)));
    _clashDio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (uri) {
          client.userAgent = globalState.ua;
          return MeowClashHttpOverrides.handleFindProxy(uri);
        };
        return client;
      },
    );
  }
  late final Dio _dio;
  late final Dio _clashDio;
  String? userAgent;
  late final _ipDetailsService = IpDetailsService(_clashDio);

  Future<IpDetails?> getIpDetails({
    required String ip,
    required String languageCode,
    CancelToken? cancelToken,
  }) =>
      _ipDetailsService.lookup(
        ip: ip,
        languageCode: languageCode,
        cancelToken: cancelToken,
      );

  Future<Response<Uint8List>> getFileResponseForUrl(
    String url, {
    Map<String, dynamic>? headers,
  }) =>
      guardTlsErrors<Response<Uint8List>>(
        url,
        () => _getFileResponseForUrl(url, headers: headers),
        action: "profile download",
      );

  Future<Response<Uint8List>> _getFileResponseForUrl(
    String url, {
    Map<String, dynamic>? headers,
  }) async {
    final requestHeaders = headers ?? {};
    requestHeaders['User-Agent'] = globalState.ua;

    final firstResponse = await _dio.get<Uint8List>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: requestHeaders,
        followRedirects: false,
        validateStatus: (status) => status != null && status < 400,
      ),
    );

    if (firstResponse.isRedirect == true) {
      final newUrl = firstResponse.headers.value('location');
      if (newUrl == null) {
        throw Exception('Redirect detected, but no location header was found.');
      }

      final redirectUri = Uri.tryParse(newUrl);
      final redirectPort = redirectUri != null && redirectUri.hasPort
          ? ':${redirectUri.port}'
          : '';
      final redirectTarget = redirectUri == null
          ? 'an unparsable Location header'
          : '${redirectUri.scheme}://${redirectUri.host}$redirectPort';
      commonPrint.log('[HTTP] profile download redirected to $redirectTarget');
      final finalResponse = await _dio.get<Uint8List>(
        newUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: requestHeaders,
          followRedirects: true,
          maxRedirects: 5,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      return finalResponse;
    }
    return firstResponse;
  }

  Future<Response> getTextResponseForUrl(String url) =>
      guardTlsErrors<Response>(
        url,
        () => _clashDio.get(
          url,
          options: Options(responseType: ResponseType.plain),
        ),
        action: "config download",
      );

  Future<MemoryImage?> getImage(String url) async {
    if (url.isEmpty) return null;
    final response = await guardTlsErrors<Response<Uint8List>>(
      url,
      () => _dio.get<Uint8List>(
        url,
        options: Options(responseType: ResponseType.bytes),
      ),
      action: "image download",
    );
    final data = response.data;
    if (data == null) return null;
    return MemoryImage(data);
  }

  Future<Map<String, dynamic>?> checkForUpdate() async {
    const url = "https://api.github.com/repos/$repository/releases/latest";
    final response = await guardTlsErrors<Response<dynamic>>(
      url,
      () => _dio.get(
        url,
        options: Options(responseType: ResponseType.json),
      ),
      action: "update check",
    );
    if (response.statusCode != 200) return null;
    final data = response.data as Map<String, dynamic>;
    final remoteVersion = data['tag_name'];
    final version = globalState.packageInfo.version;
    final hasUpdate =
        utils.compareVersions(remoteVersion.replaceAll('v', ''), version) > 0;
    if (!hasUpdate) return null;
    return data;
  }

  final Map<String, IpInfo Function(Map<String, dynamic>)> _ipInfoSources = {
    "https://api-ipv4.ip.sb/geoip": IpInfo.fromIpSbJson,
    "https://ipapi.co/json/": IpInfo.fromIpApiCoJson,
    "https://ipinfo.io/json": IpInfo.fromIpInfoIoJson,
  };

  Future<Result<IpInfo?>> checkIp({CancelToken? cancelToken}) async {
    final futures = _ipInfoSources.entries
        .map((source) => _checkIpFromSource(source, cancelToken: cancelToken))
        .toList();
    await for (final ipInfo in Stream.fromFutures(futures)) {
      if (cancelToken?.isCancelled == true) {
        return Result.error("cancelled");
      }
      if (ipInfo != null) {
        cancelToken?.cancel();
        return Result.success(ipInfo);
      }
    }
    return Result.success(null);
  }

  Future<IpInfo?> _checkIpFromSource(
    MapEntry<String, IpInfo Function(Map<String, dynamic>)> source, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _clashDio.get<Map<String, dynamic>>(
        source.key,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.json,
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      if (response.statusCode != HttpStatus.ok || response.data == null) {
        return null;
      }
      return source.value(response.data!);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return null;
      }
      commonPrint.log('Failed to check IP from ${source.key}: $e');
      return null;
    } catch (e) {
      commonPrint.log('Failed to parse IP info from ${source.key}: $e');
      return null;
    }
  }

  late final _helper = HelperClient(
    File(p.join(Platform.environment['PROGRAMDATA'] ?? r'C:\ProgramData',
        'MeowClash', 'helper.token')),
    helperPort,
  );
  bool _helperAuthFailed = false;

  Future<bool> pingHelper() async {
    try {
      final reply = await _helper.request('ping', 2);
      if (reply == 'ok') return true;
      // Older helpers exposed the core digest and need to be replaced.
      if (RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(reply)) {
        _notifyHelperAuthFailed();
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  void _notifyHelperAuthFailed() {
    if (_helperAuthFailed) return;
    _helperAuthFailed = true;
    final message = appLocalizations.helperAuthFailed;
    commonPrint.log(message);
    if (globalState.navigatorKey.currentContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_helperAuthFailed) globalState.showNotifier(message);
      });
    } else {
      globalState.showNotifier(message);
    }
  }

  Future<String?> _helperRequest(String path, int seconds,
      [Map<String, Object?>? data]) async {
    try {
      final result = await _helper.request(path, seconds, data: data);
      _helperAuthFailed = false;
      return result;
    } on HelperAuthException {
      // Shutdown and finish also run on machines that never installed TUN.
      if (!_helperAuthFailed && await pingHelper()) _notifyHelperAuthFailed();
    } catch (error) {
      commonPrint.log('Helper $path failed: ${error.runtimeType}');
    }
    return null;
  }

  Future<bool> startCoreByHelper(
    String arg, {
    required bool tunEnabled,
    required String tunDevice,
  }) async {
    final result = await _helperRequest('start', 60, {
      'path': appPath.corePath,
      'arg': arg,
      'home_dir': await appPath.homeDirPath,
      'tun_enabled': tunEnabled,
      'tun_device': tunDevice,
    });
    if (result == 'Core SHA-256 mismatch') _notifyHelperAuthFailed();
    return result == '';
  }

  Future<bool> stopCoreByHelper() async =>
      await _helperRequest('stop', 60) == '';

  Future<bool> prepareTun(String device) async =>
      await _helperRequest('tun/prepare', 30, {'device': device}) == '';

  Future<bool> finishTun() async =>
      await _helperRequest('tun/finish', 30) == '';

  Future<bool> recoverTunNow() async =>
      await _helperRequest('tun/recover', 30) == '';

  Future<bool> cleanupTun(String device) async =>
      await _helperRequest('tuncleanup', 30, {'device': device}) == '';

  Future<bool> checkTunHealth(String device) async =>
      await _helperRequest('tun/health', 5, {'device': device}) == 'true';

  Future<bool> helperCoreActive() async =>
      await _helperRequest('session', 2) == 'true';

  Future<Map<String, dynamic>?> recoverTunAtStartup() async {
    if (!Platform.isWindows) return null;
    var helperRunning = await pingHelper();
    var serviceStarted = false;
    if (!helperRunning) {
      serviceStarted = await windows?.tryStartExistingService() == true;
      if (serviceStarted) {
        for (var attempt = 0; attempt < 60; attempt++) {
          if (await pingHelper()) {
            helperRunning = true;
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
    }
    final coreActive = helperRunning && await helperCoreActive();

    final programData =
        Platform.environment['PROGRAMDATA'] ?? r'C:\ProgramData';
    final lockFile = File(p.join(programData, 'MeowClash', 'tun.lock'));
    final backupFile = File('${lockFile.path}.bak');
    bool hasRecoveryLock() => lockFile.existsSync() || backupFile.existsSync();
    if (!coreActive && hasRecoveryLock()) {
      final recoveryStarted = helperRunning
          ? await recoverTunNow()
          : !serviceStarted &&
              (windows?.runas(appPath.helperPath, '--recover-tun') == true);
      if (recoveryStarted) {
        for (var attempt = 0; attempt < 60; attempt++) {
          if (!hasRecoveryLock()) break;
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
    }

    if (serviceStarted && !helperRunning) {
      return {
        'status': 'partial',
        'errors': ['The helper service did not become available for recovery.'],
      };
    }

    String? markerJson;
    if (helperRunning) {
      try {
        markerJson = await _helper.request('recovery', 3);
      } catch (error) {
        commonPrint.log('Could not read TUN recovery report: $error');
      }
    } else {
      final markerFile =
          File(p.join(programData, 'MeowClash', 'recovery.json'));
      if (markerFile.existsSync()) {
        markerJson = await markerFile.readAsString();
        await markerFile.delete();
      }
    }
    if (markerJson == null || markerJson.isEmpty) {
      if (hasRecoveryLock()) {
        return {
          'status': 'partial',
          'errors': ['The TUN recovery lock is still present.'],
        };
      }
      return null;
    }
    try {
      return json.decode(markerJson) as Map<String, dynamic>;
    } catch (error) {
      commonPrint.log('Invalid TUN recovery report: $error');
      return {
        'status': 'failed',
        'errors': [markerJson]
      };
    }
  }

  Future<String> getHelperLogs() async =>
      await _helperRequest('logs', 3) ??
      (_helperAuthFailed ? appLocalizations.helperAuthFailed : '');

  Future<Map<String, dynamic>?> getCoreVersion() async {
    try {
      final response = await _dio
          .get<Map<String, dynamic>>(
            "http://$defaultExternalController/version",
            options: Options(responseType: ResponseType.json),
          )
          .timeout(const Duration(seconds: 2));

      if (response.statusCode != HttpStatus.ok) return null;
      return response.data;
    } catch (_) {
      return null;
    }
  }
}

final request = Request();
