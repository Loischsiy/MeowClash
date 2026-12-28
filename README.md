<div align="center">

<img src="assets/images/icon.png" alt="MeowClash Logo" width="100" height="100" />

# MeowClash

[![Downloads](https://img.shields.io/github/downloads/Loischsiy/MeowClash/total?style=flat-square&logo=github&color=b966cf)](https://github.com/Loischsiy/MeowClash/releases/)
[![Last Version](https://img.shields.io/github/release/Loischsiy/MeowClash/all.svg?style=flat-square&color=8c52ff)](https://github.com/Loischsiy/MeowClash/releases/)
[![License](https://img.shields.io/github/license/Loischsiy/MeowClash?style=flat-square&color=4296f4)](LICENSE)
[![Platform Support](https://img.shields.io/badge/platform-Android%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20iOS-e84393?style=flat-square)](#download)

**English** | [**Suomi**](README_FI.md) | [**Русский**](README_RU.md) | [**Українська**](README_UK.md) | [**日本語**](README_JA.md) | [**简体中文**](README_ZH.md)

</div>

---

**MeowClash** is a modern, feature-rich, and open-source multi-platform proxy client based on the **ClashMeta (mihomo)** core. It provides a beautiful Material You UI for managing your proxy connections, is completely ad-free, and runs natively on Android, Windows, macOS, Linux, and iOS.

*MeowClash is a fork of the excellent [FlClashX](https://github.com/pluralplay/FlClashX) project.*

---

## 📸 Preview

<p align="center"><sub>Click a preview to open the full-quality video.</sub></p>

### Desktop
<div align="center">
  <a href="snapshots/macos.mov"><img alt="MeowClash on macOS" src="snapshots/macos.webp" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a>
  <br><sub>macOS</sub>
  <br><br>
  <img alt="MeowClash on Windows" src="snapshots/desktop.gif" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);">
  <br><sub>Windows</sub>
</div>

### Mobile
<div align="center">
  <table>
    <tr>
      <th>Android</th>
      <th>iOS</th>
    </tr>
    <tr>
      <td><a href="snapshots/android.mp4"><img alt="MeowClash on Android" src="snapshots/android.webp" width="270" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
      <td><a href="snapshots/ios.mp4"><img alt="MeowClash on iOS" src="snapshots/ios.webp" width="300" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
    </tr>
  </table>
</div>

---

## 🎨 Key Features

### ✨ UI & Styling (Material You)
- **Material 3 Interface**: Clean, modern, adaptive UI inspired by Surfboard.
- **Dynamic Themes**: Multiple color schemes (TonalSpot, Fidelity, Monochrome, Neutral, Vibrant, Expressive, Content, Rainbow, FruitSalad) supporting dark mode, light mode, and pure black mode.
- **Adaptive Spacing & Columns**: Customize layout density (tight, standard, loose) and grid columns (1 to 4 columns) depending on your device's screen size.
- **Responsive Layout**: Seamless transition between mobile and desktop layouts.

### ⚙️ Proxy Engine (ClashMeta / mihomo)
- **High-Performance Core**: Uses the powerful Go-based `mihomo` core under the hood.
- **Outline Shadowsocks prefixes**: Supports TCP salt prefixes (`prefix`) and UDP salt prefixes (`udp-prefix`) in Clash YAML and imported `ss://` links. Prefixes require an AEAD cipher and are not supported with `2022-blake3-*` ciphers. Outline `ssconf://` access-key URLs are not imported directly; convert them to a Clash YAML profile first.
- **Outbound Modes**: Supports `Rule`, `Global`, and `Direct` routing.
- **Real-Time Statistics**: Dynamic network speed charts (Upload/Download) and overall traffic monitoring.
- **Proxy Provider Controls**: Sort proxy nodes by delay, name, or default configuration.
- **Concurrent URL Tests**: 32 simultaneous delay tests on Windows, macOS and Linux, 10 on Android and iOS; change the limit in Settings, or enter 0 to remove it.
- **Auto-Close Connections**: Automatically terminate active connections when switching proxy nodes.
- **Proxy Chains (Chain Mode)**: Build multi-hop chains (entry → exit) that route traffic through several proxies in sequence via `dialer-proxy`. Toggle **Chain Mode** right from the Proxies page to send all traffic through a selected chain while keeping your subscription rules intact; disabling it (or removing all chains) returns to normal mode automatically.

### 🛡️ Network & Advanced Core Options
- **System Proxy**: Easily toggle system-wide proxy settings for Windows and macOS.
- **TUN Mode**: Route all system-level network traffic via a virtual network adapter (requires Administrator/root privileges).
- **Split Tunneling (Access Control)**: (Android) Whitelist or blacklist specific applications, and filter system apps.
- **DNS Override**: Customize nameservers, default nameservers, fallbacks, proxy nameservers, and force DOH (DNS-over-HTTPS) HTTP/3 prioritization.
- **LAN Access (AllowLan)**: Allow other devices on the local network to connect through your proxy.
- **Bypass Domains**: Set list of domains that should bypass the system proxy.
- **IPv6 Support**: Fully toggle IPv6 inbound traffic routing.
- **Low Memory Loader**: Enable Go Low Memory mode for Geo databases to save resources.
- **Site Availability Widget**: Dashboard card that checks whether Reddit, Gemini, Cloudflare and other services are reachable through the current node; blocked sites show a "blocked" icon and "Unavailable" instead of latency. Tap it for the full list grouped by category.
- **Core Status Dialog**: Tap the memory card to see Go memory (allocated / reclaimable with %), goroutines, heap objects, rule/proxy/group/provider counts and active GEO databases, plus separate RAM usage of the Flutter shell and the core.

### ☁️ Sync, Encryption & Provider Features
- **WebDAV Synchronization**: Backup and restore your configuration and profiles remotely.
- **Encrypted Subscription Decryption**: Decrypt base64-encoded encrypted subscriptions (AES-256-CBC, key derived via PBKDF2) using custom headers `meowclash-password` and `meowclash-password-iterations`.
- **Custom Header Processing**:
  - `announce`: Displays custom notifications/announcements to users.
  - `support-url`: Provides direct support links in the profile details.
  - `profile-update-interval`: Enforces specific subscription auto-update intervals.
  - `x-hwid-limit`: Shows device limit warnings with a dedicated hardware-ID registration dialog.

### 💻 Desktop Integration & Extra Utilities
- **Minimize to System Tray**: Keeps running quietly in the background when the main window is closed.
- **Autostart Settings**: Set to Auto-run, Auto-launch (start on boot), and Silent-launch (start hidden).
- **Global Hotkeys**: Bind keyboard shortcuts for showing/hiding the window, starting/stopping VPN, toggling proxy modes, and controlling TUN mode.
- **UWP Loopback Unlocker**: (Windows) Tool to easily enable loopback network access for Windows Store (UWP) apps.
- **Send to TV (TV Sync)**: Share configuration profiles to Android TV/Smart TVs easily using QR code scanning or network transfer.
- **Diagnostic Tools**: Live request viewer, connection details manager, detailed logs console with export capability, and clean data reset options.

---

## 🔧 OS-Specific Requirements

### Windows

The desktop app runs without elevation. SYSTEM and Administrators can write `%PROGRAMDATA%\MeowClash\helper.token`; Users have read access. This blocks requests without the token, but other local processes that can read the file can also control the service. If authentication fails, restart the service and reinstall it if necessary.

### Linux
TUN requires `setcap` and `getcap` from libcap (`libcap2-bin` on Debian/Ubuntu). The app no longer grants setuid root. If an older installation left that permission on the core, reinstall the core before enabling TUN. NixOS users should use the module below.

Before running the application, make sure to install the required system libraries:
```bash
# Ubuntu / Debian
sudo apt-get install libayatana-appindicator3-dev libkeybinder-3.0-dev

# Arch Linux
sudo pacman -S libayatana-appindicator libayatana-indicator libkeybinder3 

# Fedora
sudo dnf install libayatana-appindicator-gtk3-devel keybinder3-devel

# Alpine
sudo apk add libayatana-appindicator-dev keybinder3-dev
```

### NixOS (Flake)

If you are using NixOS, you can use the provided Flake input and NixOS module.

Add the input to your `flake.nix`:
```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    meowclash.url = "github:Loischsiy/MeowClash";
  };

  outputs = { self, nixpkgs, meowclash, ... }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      modules = [
        # Import the module
        meowclash.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

Then configure the program in your `configuration.nix`:
```nix
{
  # Enable the program and optionally TUN mode (sets up a capability wrapper for the core)
  programs.meowclash = {
    enable = true;
    tunMode.enable = true; # Required for TUN mode to work without root permissions
  };
}
```

### Android
Supports control via third-party automation tools (such as Tasker) using Intents:
- **Start VPN**: `com.meowclash.app.action.START`
- **Stop VPN**: `com.meowclash.app.action.STOP`
- **Toggle VPN**: `com.meowclash.app.action.TOGGLE`

---

## 📥 Download

Grab the latest pre-compiled binaries from the release pages:

<div>
  <a href="https://github.com/Loischsiy/MeowClash/releases"><img alt="Get it on GitHub" src="snapshots/get-it-on-github.svg" width="220px"/></a>
  <a href="obtainium://add/https://github.com/Loischsiy/MeowClash"><img alt="Get it on Obtainium" src="snapshots/get-it-on-obtainium.svg" width="220px"/></a><br>
  <a href="https://gitlab.com/Loischsiy/MeowClash/-/releases"><img alt="Get it on GitLab" src="snapshots/get-it-on-gitlab.svg" width="220px"/></a>
  <a href="https://gitverse.ru/Loischsiy/meowclash/releases"><img alt="Get it on GitVerse" src="snapshots/get-it-on-gitverse.svg" width="220px"/></a>
</div>

---

## 🛠️ Building from Source

### Platform & Architecture Support

| Platform | Architectures | Output |
| --- | --- | --- |
| Android | ARMv7, ARM64, x86-64 | Per-ABI APKs + universal APK |
| Windows | x64, ARM64 | Installer (`.exe`) + portable ZIP |
| Linux | x64, ARM64 | DEB, RPM, AppImage, portable `.tar.gz` |
| macOS | x64, ARM64 | DMG |
| iOS / iPadOS 15+ | ARM64, physical devices only | **Unsigned** IPA — you must sign it yourself |
| NixOS | `x86_64-linux`, `aarch64-linux` | Flake package + NixOS module |

### Prerequisites

1. **Flutter SDK** — `3.35.7` for Android, macOS and Linux x64; `3.44.1` for Windows ARM64 and iOS.
2. **Golang** — `1.24.0` (`1.26.0` for the iOS bridge), required to build the proxy core.
3. **Windows**: **Rust** (add the `aarch64-pc-windows-msvc` target for ARM64), the Visual Studio C++ toolchain and **Inno Setup** with ARM64 support.
4. **Android**: **Android SDK** + **NDK**, with the `ANDROID_NDK` environment variable set.
5. **iOS**: **full Xcode** (Command Line Tools alone do not include the iPhoneOS SDK) and **CocoaPods**. Simulator builds are rejected.

### Build Steps

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Loischsiy/MeowClash.git
   cd MeowClash
   ```

2. **Fetch Flutter packages:**
   ```bash
   flutter pub get
   ```

3. **Generate code (for models, providers, and l10n):**
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   flutter pub run intl_utils:generate
   ```

4. **Build the application using the setup helper:**
   ```bash
   dart setup.dart android                       # all ABIs: universal + 3 split APKs
   dart setup.dart android --arch arm64          # single ABI
   dart setup.dart windows --arch <arm64|amd64>
   dart setup.dart linux   --arch <arm64|amd64>
   dart setup.dart macos   --arch <arm64|amd64>
   dart setup.dart ios     --arch arm64          # unsigned IPA in dist/
   ```

   Add `--out core` to build only the proxy core. Windows and Linux packaging also needs the
   `flutter_distributor` checkout, which the setup script clones for you. Cross-building Windows
   ARM64 from an x64 host requires an SDK that still accepts `--target-platform`; building on a
   matching host always works.

### 📱 iOS Signing

The published IPA is **unsigned and not directly installable**. Re-signing only the outer app is not
enough — the embedded `PacketTunnel.appex` needs its own provisioning profile with the
**Network Extensions (Packet Tunnel)** and **App Groups** capabilities.

1. Set a unique `APP_BUNDLE_ID` and `APP_GROUP_ID` in `ios/Config/Identifiers.xcconfig`. The extension uses `<APP_BUNDLE_ID>.PacketTunnel`.
2. Register both App IDs and the App Group with your Apple Developer team, enabling **Network Extensions** and **App Groups** for both.
3. Create `ios/Config/Signing.xcconfig` (gitignored) containing `DEVELOPMENT_TEAM = YOUR_APPLE_TEAM_ID`.
4. Run `flutter pub get`, then `dart setup.dart ios --arch arm64 --out core`, then `cd ios && pod install`.
5. Open `ios/Runner.xcworkspace`, select a physical device, verify signing on **both** targets, then run or archive.

Never commit certificates, private keys, provisioning profiles or `Signing.xcconfig`.

**iOS limitations:** no kill switch, no per-app routing and no leak-prevention guarantee. The VPN
extension runs under a tight memory budget (32 MiB Go soft limit) and requests are capped at 8 MiB,
so very large geodata or rule sets can be terminated by the system. Android-only features (per-app
access control, system proxy, allow-bypass) are unavailable, and disabling IPv6 only removes IPv6
routes — it is not an IPv6 kill switch.

---

## 🔄 Fork Context & Important Changes

### Provider-Override System Refactoring (May 2026)
The custom `meowclash-*` override system was fully removed. Previously, these settings were only read from the subscription's HTTP **response headers** (rather than the profile's YAML body), making YAML overrides inside profiles non-functional.

- **Kept & Fully Working**:
  - **Subscription Decryption**: Headers `meowclash-password` and `meowclash-password-iterations` continue to decrypt secure base64 subscription payloads natively.
  - **Special Response Headers**: `announce` (announcement banner), `support-url`, `profile-update-interval` (auto-update frequency control), and `x-hwid-limit` (device limit dialog).
- **Deleted Settings (Now fully user-controlled via settings)**:
  `meowclash-settings`, `meowclash-hex`, `meowclash-widgets`, `meowclash-view`, `meowclash-custom`, `meowclash-androidsecure`, `meowclash-servicename`, `meowclash-servicelogo`, `meowclash-serverinfo`, `meowclash-globalmode`, `meowclash-denywidgets`, `meowclash-background`. Users now have complete manual control over application startup behavior, background options, and themes.

---

## 🤝 Acknowledgements

- [FlClashX](https://github.com/pluralplay/FlClashX) — The original project this app is based on.
- [mihomo (ClashMeta)](https://github.com/MetaCubeX/mihomo) — The high-performance proxy engine powering the core.
- All contributors who helped test and translate the application.

## 📄 License
MeowClash is open-source and released under the [GPL-3.0 License](LICENSE).

Third-party notices live in [`LICENSES/`](LICENSES/) — the bundled country names in `lib/common/ip_country_names.dart` come from [Unicode CLDR](LICENSES/unicode.txt).
