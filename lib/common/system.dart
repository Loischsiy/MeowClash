import 'dart:io';
import 'dart:io' as io;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:meowclash/common/common.dart';
import 'package:meowclash/enum/enum.dart';
import 'package:meowclash/plugins/app.dart';
import 'package:meowclash/state.dart';
import 'package:meowclash/widgets/input.dart';
import 'package:flutter/services.dart';

class System {
  factory System() {
    _instance ??= System._internal();
    return _instance!;
  }

  System._internal();
  static System? _instance;
  List<String>? originDns;

  /// Tracks whether elevation has been attempted in this process to prevent
  /// repeated UAC prompts when the helper service install does not produce
  /// a pingable helper.
  bool _hasAttemptedElevation = false;

  bool get isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  bool get isMobile => Platform.isAndroid || Platform.isIOS;

  Future<bool> get isAndroidTV async {
    if (!Platform.isAndroid) return false;
    final deviceInfo = await DeviceInfoPlugin().androidInfo;
    return deviceInfo.systemFeatures.contains('android.software.leanback');
  }

  Future<int> get version async {
    final deviceInfo = await DeviceInfoPlugin().deviceInfo;
    return switch (Platform.operatingSystem) {
      "macos" => (deviceInfo as MacOsDeviceInfo).majorVersion,
      "android" => (deviceInfo as AndroidDeviceInfo).version.sdkInt,
      "ios" => int.tryParse(
              (deviceInfo as IosDeviceInfo).systemVersion.split('.').first) ??
          0,
      "windows" => (deviceInfo as WindowsDeviceInfo).majorVersion,
      String() => 0
    };
  }

  Future<bool> checkIsAdmin() async {
    final corePath = await appPath.resolvedCorePath;
    if (Platform.isWindows) {
      final result = await windows?.checkService();
      return result == WindowsHelperServiceStatus.running;
    } else if (Platform.isMacOS) {
      final result = await Process.run('stat', ['-f', '%Su:%Sg %Sp', corePath]);
      final output = result.stdout.trim();
      if (output.startsWith('root:admin') && output.contains('rws')) {
        return true;
      }
      return false;
    } else if (Platform.isLinux) {
      return _linuxCoreHasNetAdminCapability(corePath);
    }
    return true;
  }

  Future<bool> _linuxCoreHasNetAdminCapability(String corePath) async {
    final getcap = await _resolveExecutable('getcap');
    if (getcap == null) return false;
    final ProcessResult result;
    try {
      result = await Process.run(getcap, [corePath]);
    } on ProcessException {
      return false;
    }
    final output = result.stdout.toString();
    return result.exitCode == 0 &&
        output.contains('cap_net_admin') &&
        (output.contains('=ep') || output.contains('+ep'));
  }

  /// Returns true if [name] is an executable found on PATH.
  Future<bool> _hasExecutable(String name) async {
    try {
      final result = await Process.run(
        'sh',
        ['-c', r'command -v -- "$1"', '_', name],
      );
      return result.exitCode == 0 && result.stdout.toString().trim().isNotEmpty;
    } on ProcessException {
      return false;
    }
  }

  /// Resolves [name] to an absolute executable path.
  ///
  /// This matters for privilege-elevation helpers: both `pkexec` and `sudo`
  /// run the target with a sanitized PATH that frequently omits `/usr/sbin`
  /// and `/sbin` (where `setcap` lives), and `pkexec` does not search PATH the
  /// way a shell does. Passing a bare name like `setcap` then fails with
  /// exit 127 ("No such file or directory") even though the tool is installed.
  /// We first try `command -v`, then fall back to well-known sbin/bin
  /// locations. Returns null if the executable cannot be found anywhere
  /// (e.g. a minimal distro shipped without libcap's setcap binary).
  Future<String?> _resolveExecutable(String name) async {
    try {
      final result = await Process.run(
        'sh',
        ['-c', r'command -v -- "$1"', '_', name],
      );
      if (result.exitCode == 0) {
        final path = result.stdout.toString().trim();
        if (path.startsWith('/')) {
          return path;
        }
      }
    } on ProcessException {
      // Ignore and try the well-known locations below.
    }
    const candidateDirs = [
      '/usr/sbin/',
      '/sbin/',
      '/usr/bin/',
      '/bin/',
      '/usr/local/sbin/',
      '/usr/local/bin/',
    ];
    for (final dir in candidateDirs) {
      final candidate = '$dir$name';
      if (await File(candidate).exists()) {
        return candidate;
      }
    }
    return null;
  }

  /// Ensures the Linux `/dev/net/tun` device exists by loading the kernel
  /// `tun` module when necessary.
  ///
  /// Granting cap_net_admin to the core is not enough for TUN: the core also
  /// has to open `/dev/net/tun`. If the `tun` module is not loaded that node
  /// is absent and the core reports "configure tun interface: no such file or
  /// directory" (ENOENT) — which is distinct from a missing capability
  /// (EPERM, "operation not permitted"). We load the module with a single
  /// graphical prompt (pkexec), and surface a clear, actionable message if it
  /// still cannot be loaded.
  Future<void> _ensureLinuxTunDevice() async {
    if (!Platform.isLinux) {
      return;
    }
    if (await File('/dev/net/tun').exists()) {
      return;
    }
    // modprobe lives in /usr/sbin or /sbin and needs root, so resolve its
    // absolute path for the same PATH-sanitization reason as setcap.
    final modprobePath = await _resolveExecutable('modprobe');
    if (modprobePath == null) {
      globalState.showNotifier(
        'TUN needs the kernel "tun" module but modprobe was not found. '
        'Run: sudo modprobe tun',
      );
      return;
    }
    if (await _hasExecutable('pkexec')) {
      final result = await Process.run('pkexec', [modprobePath, 'tun']);
      if (result.exitCode == 0 && await File('/dev/net/tun').exists()) {
        return;
      }
      commonPrint.log(
        'authorizeCore: pkexec modprobe tun failed '
        '(exit ${result.exitCode}): ${result.stderr}',
      );
    }
    if (await File('/dev/net/tun').exists()) {
      return;
    }
    globalState.showNotifier(
      'Could not load the "tun" kernel module automatically. '
      'Run "sudo modprobe tun" and add "tun" to /etc/modules-load.d/tun.conf '
      'to enable TUN mode.',
    );
  }

  Future<AuthorizeCode> authorizeCore() async {
    if (Platform.isIOS) return AuthorizeCode.none;
    if (Platform.isAndroid) {
      return AuthorizeCode.error;
    }

    if (Platform.isMacOS) {
      return AuthorizeCode.none;
    }

    final corePath = await appPath.resolvedCorePath;

    final isAdmin = await checkIsAdmin();
    if (isAdmin) {
      // File capabilities survive a reboot even if the tun module was unloaded.
      if (Platform.isLinux && !appPath.isNixPackage) {
        await _ensureLinuxTunDevice();
      }
      return AuthorizeCode.none;
    }

    if (Platform.isWindows) {
      // First, try to start existing service without UAC
      final startedWithoutUac = await windows?.tryStartExistingService();
      if (startedWithoutUac == true) {
        return AuthorizeCode.success;
      }

      // If a previous attempt in this session already failed to produce a
      // working helper, do not re-prompt for UAC — the user has no way to
      // resolve a service failure at runtime and another prompt
      // only produces the infinite admin-prompt loop reported as a bug.
      if (_hasAttemptedElevation) {
        return AuthorizeCode.error;
      }
      _hasAttemptedElevation = true;

      // Service not installed or couldn't start - need to install with UAC
      final result = await windows?.installService();
      if (result == true) {
        return AuthorizeCode.success;
      }
      return AuthorizeCode.error;
    } else if (Platform.isLinux) {
      if (appPath.isNixPackage) {
        globalState.showNotifier(
          'TUN mode on NixOS requires programs.meowclash.tunMode.enable = true and a system rebuild.',
        );
        return AuthorizeCode.error;
      }
      final setcapPath = await _resolveExecutable('setcap');
      if (setcapPath == null) {
        globalState.showNotifier(appLocalizations.installLibcap);
        return AuthorizeCode.error;
      }
      await _ensureLinuxTunDevice();
      final command = [setcapPath, 'cap_net_admin,cap_net_raw+ep', corePath];
      if (await _hasExecutable('pkexec')) {
        final result = await Process.run('pkexec', command);
        if (result.exitCode == 0) {
          return AuthorizeCode.success;
        }
        commonPrint.log(
          'authorizeCore: pkexec setcap failed (exit ${result.exitCode}): '
          '${result.stderr}',
        );
        // Respect cancellation of the graphical prompt.
        if (result.exitCode == 126) return AuthorizeCode.error;
      }

      // Keep the sudo password off the command line.
      final password = await globalState.showCommonDialog<String>(
        child: InputDialog(
          title: appLocalizations.pleaseInputAdminPassword,
          value: '',
        ),
      );
      if (password == null || password.isEmpty) {
        return AuthorizeCode.error;
      }

      final process = await Process.start('sudo', ['-S', '-k', ...command]);
      process.stdin.writeln(password);
      await process.stdin.close();
      await Future.wait(
          [process.stdout.drain<void>(), process.stderr.drain<void>()]);
      return await process.exitCode == 0
          ? AuthorizeCode.success
          : AuthorizeCode.error;
    }
    return AuthorizeCode.error;
  }

  Future<String?> getMacOSDefaultServiceName() async {
    if (!Platform.isMacOS) {
      return null;
    }
    final result = await Process.run('route', ['-n', 'get', 'default']);
    final output = result.stdout.toString();
    final deviceLine = output
        .split('\n')
        .firstWhere((s) => s.contains('interface:'), orElse: () => "");
    final lineSplits = deviceLine.trim().split(' ');
    if (lineSplits.length != 2) {
      return null;
    }
    final device = lineSplits[1];
    final serviceResult = await Process.run(
      'networksetup',
      ['-listnetworkserviceorder'],
    );
    final serviceResultOutput = serviceResult.stdout.toString();
    final currentService = serviceResultOutput.split('\n\n').firstWhere(
          (s) => s.contains("Device: $device"),
          orElse: () => "",
        );
    if (currentService.isEmpty) {
      return null;
    }
    final currentServiceNameLine = currentService.split("\n").firstWhere(
        (line) => RegExp(r'^\(\d+\).*').hasMatch(line),
        orElse: () => "");
    // Strip the leading "(N) " index; the rest is the full service name, which
    // can contain spaces ("Thunderbolt Ethernet", "USB 10/100/1000 LAN"). The
    // old split(' ')[1] truncated multi-word names, silently breaking auto
    // system-DNS (and poisoning originDns with networksetup's error text) on
    // wired/USB adapters.
    final name =
        currentServiceNameLine.trim().replaceFirst(RegExp(r'^\(\d+\)\s*'), '');
    return name.isEmpty ? null : name;
  }

  Future<List<String>?> getMacOSOriginDns() async {
    if (!Platform.isMacOS) {
      return null;
    }
    final deviceServiceName = await getMacOSDefaultServiceName();
    if (deviceServiceName == null) {
      return null;
    }
    final result = await Process.run(
      'networksetup',
      ['-getdnsservers', deviceServiceName],
    );
    final output = result.stdout.toString().trim();
    if (output.startsWith("There aren't any DNS Servers set on")) {
      originDns = [];
    } else {
      originDns = output.split("\n");
    }
    return originDns;
  }

  Future<void> setMacOSDns(bool restore) async {
    if (!Platform.isMacOS) {
      return;
    }
    final serviceName = await getMacOSDefaultServiceName();
    if (serviceName == null) {
      return;
    }
    final prefs = await preferences.sharedPreferencesCompleter.future;
    const originKey = "macos_origin_dns";
    const needAddDns = "1.1.1.1"; // Cloudflare DNS
    List<String>? nextDns;
    if (restore) {
      // Prefer the persisted true origin over the in-memory snapshot (which is
      // lost on crash/restart), then clear it so the next session starts clean.
      nextDns = prefs?.getStringList(originKey) ?? originDns;
      await prefs?.remove(originKey);
    } else {
      final saved = prefs?.getStringList(originKey);
      final origin = saved ?? await system.getMacOSOriginDns();
      if (origin == null) {
        return;
      }
      // Persist the TRUE pre-injection DNS exactly once. Preferring a persisted
      // snapshot over the live read means a crash-polluted live value (already
      // carrying 1.1.1.1 from a prior unclean exit) can never become the
      // "origin" and get baked in permanently. A genuine 1.1.1.1 user keeps
      // their value because we never strip it from the saved snapshot.
      if (saved == null) {
        await prefs?.setStringList(originKey, origin);
      }
      nextDns = origin.contains(needAddDns)
          ? List<String>.from(origin)
          : (List<String>.from(origin)..add(needAddDns));
    }
    if (nextDns == null) {
      return;
    }
    await Process.run(
      'networksetup',
      [
        '-setdnsservers',
        serviceName,
        if (nextDns.isNotEmpty) ...nextDns,
        if (nextDns.isEmpty) "Empty",
      ],
    );
  }

  Future<void> back() async {
    await app?.moveTaskToBack();
    await window?.hide();
  }

  Future<void> exit() async {
    // iOS apps must not terminate the process programmatically. The independent
    // VPN is stopped only by an explicit VPN action, never by Flutter disposal.
    if (Platform.isIOS) return;
    commonPrint.log("System: Exiting application...");
    if (Platform.isAndroid) {
      commonPrint.log("System: Calling SystemNavigator.pop()");
      await SystemNavigator.pop();
      return;
    }
    // Desktop: terminate the whole process. Closing only the window is not
    // enough — if the platform intercepts the close (e.g. window_manager's
    // setPreventClose on Windows), the GUI process can survive after the core
    // has already been shut down. That leaves a "zombie": the interface keeps
    // working while the app has vanished from the task manager, and background
    // timers keep writing to the now-dead core socket (StreamSink is closed).
    // exit(0) guarantees the process is actually gone.
    commonPrint.log("System: Closing window...");
    try {
      await window?.close();
    } catch (e) {
      commonPrint.log("System: window.close() failed: $e");
    }
    commonPrint.log("System: Forcing process exit");
    io.exit(0);
  }
}

final system = System();
