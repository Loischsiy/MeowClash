<div align="center">

<img src="assets/images/icon.png" alt="MeowClash Logo" width="100" height="100" />

# MeowClash

[![Downloads](https://img.shields.io/github/downloads/Loischsiy/MeowClash/total?style=flat-square&logo=github&color=b966cf)](https://github.com/Loischsiy/MeowClash/releases/)
[![Last Version](https://img.shields.io/github/release/Loischsiy/MeowClash/all.svg?style=flat-square&color=8c52ff)](https://github.com/Loischsiy/MeowClash/releases/)
[![License](https://img.shields.io/github/license/Loischsiy/MeowClash?style=flat-square&color=4296f4)](LICENSE)
[![Platform Support](https://img.shields.io/badge/platform-Android%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20iOS-e84393?style=flat-square)](#скачать)

[**English**](README.md) | [**Suomi**](README_FI.md) | **Русский** | [**Українська**](README_UK.md) | [**日本語**](README_JA.md) | [**简体中文**](README_ZH.md)

</div>

---

**MeowClash** — это современный, многофункциональный мультиплатформенный прокси-клиент с открытым исходным кодом на базе ядра **ClashMeta (mihomo)**. Он предлагает красивый интерфейс в стиле Material You для управления вашими прокси-соединениями, полностью лишен рекламы и нативно работает на Android, Windows, macOS, Linux и iOS.

*MeowClash является форком отличного проекта [FlClashX](https://github.com/pluralplay/FlClashX).*

---

## 📸 Предварительный просмотр

<p align="center"><sub>Нажмите на превью, чтобы открыть видео в полном качестве.</sub></p>

### На компьютере (Десктоп)
<div align="center">
  <a href="snapshots/macos.mov"><img alt="MeowClash на macOS" src="snapshots/macos.webp" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a>
  <br><sub>macOS</sub>
  <br><br>
  <img alt="MeowClash на Windows" src="snapshots/desktop.gif" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);">
  <br><sub>Windows</sub>
</div>

### На мобильных устройствах
<div align="center">
  <table>
    <tr>
      <th>Android</th>
      <th>iOS</th>
    </tr>
    <tr>
      <td><a href="snapshots/android.mp4"><img alt="MeowClash на Android" src="snapshots/android.webp" width="270" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
      <td><a href="snapshots/ios.mp4"><img alt="MeowClash на iOS" src="snapshots/ios.webp" width="300" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
    </tr>
  </table>
</div>

---

## 🎨 Ключевые возможности

### ✨ Интерфейс и стиль (Material You)
- **Интерфейс Material 3**: Чистый, современный, адаптивный дизайн, вдохновленный Surfboard.
- **Динамические темы**: Множество цветовых схем (TonalSpot, Fidelity, Monochrome, Neutral, Vibrant, Expressive, Content, Rainbow, FruitSalad) с поддержкой темного, светлого и глубокого черного режимов.
- **Настройка сетки и отступов**: Регулируйте плотность интерфейса (компактный, стандартный, просторный) и количество колонок (от 1 до 4) под размер экрана вашего устройства.
- **Адаптивный макет**: Автоматический переход между мобильным и десктопным интерфейсами.

### ⚙️ Прокси-движок (ClashMeta / mihomo)
- **Высокопроизводительное ядро**: Под капотом используется мощное ядро `mihomo` (написанное на Go).
- **Префиксы Outline в Shadowsocks**: Поддерживаются TCP-префикс соли (`prefix`) и UDP-префикс (`udp-prefix`) в Clash YAML и импортируемых ссылках `ss://`. Префиксы работают с AEAD-шифрами, но не с `2022-blake3-*`. Ссылки доступа Outline `ssconf://` напрямую не импортируются — сначала преобразуйте их в профиль Clash YAML.
- **Режимы маршрутизации**: Поддержка режимов «Правила» (Rule), «Глобальный» (Global) и «Прямой» (Direct).
- **Статистика в реальном времени**: Динамические графики скорости сети (загрузка/отдача) и учет общего трафика.
- **Управление группами прокси**: Сортировка узлов прокси по задержке, имени или конфигурации по умолчанию.
- **Одновременные тесты URL**: 32 параллельных проверок задержки на Windows, macOS и Linux, 10 на Android и iOS; лимит меняется в настройках, 0 — без лимита.
- **Автозакрытие соединений**: Автоматический разрыв активных подключений при смене прокси-узла.
- **Прокси-цепочки (режим цепочек)**: Создание многоузловых цепочек (вход → выход), которые пропускают трафик через несколько прокси последовательно с помощью `dialer-proxy`. Включайте **режим цепочек** прямо со страницы «Прокси», чтобы направить весь трафик через выбранную цепочку, сохраняя правила подписки; при отключении (или удалении всех цепочек) автоматически возвращается обычный режим.

### 🛡️ Сетевые и системные настройки
- **Системный прокси**: Быстрое включение и выключение системных настроек прокси для Windows и macOS.
- **Режим TUN**: Маршрутизация всего сетевого трафика системы через виртуальный сетевой адаптер (требуются права администратора/root).
- **Раздельное туннелирование (Access Control)**: (Android) Настройка черных и белых списков приложений, фильтрация системных приложений.
- **Переопределение DNS**: Настройка серверов имен (nameservers), DNS по умолчанию, fallback-серверов, прокси-серверов DNS, а также приоритет использования DOH (DNS-over-HTTPS) с поддержкой HTTP/3.
- **Доступ из локальной сети (AllowLan)**: Разрешение другим устройствам в локальной сети подключаться через ваш прокси.
- **Обход доменов (Bypass)**: Настройка списков доменов, которые должны направляться в обход системного прокси.
- **Поддержка IPv6**: Полное переключение маршрутизации входящего и исходящего IPv6-трафика.
- **Режим низкой памяти**: Включение режима низкого потребления памяти для баз данных Geo (Geo Low Memory Mode).
- **Виджет «Проверка доступности»**: Карточка на главной, которая проверяет доступность Reddit, Gemini, Cloudflare и других сервисов через текущий узел; для заблокированных сайтов вместо пинга показывается значок блокировки и «Недоступно». По нажатию открывается полный список по категориям.
- **Диалог «Статус ядра»**: По нажатию на карточку памяти показывает память Go (выделено / к возврату в %), goroutines, объекты кучи, число правил, прокси, групп и наборов, активные GEO-базы, а также отдельное потребление RAM оболочкой Flutter и ядром.

### ☁️ Синхронизация, шифрование и функции провайдеров
- **Синхронизация через WebDAV**: Резервное копирование и восстановление ваших профилей и настроек в облаке.
- **Дешифрование защищенных подписок**: Поддержка расшифровки зашифрованных подписок в формате base64 (AES-256-CBC, ключ выводится через PBKDF2) с использованием пользовательских заголовков `meowclash-password` и `meowclash-password-iterations`.
- **Обработка кастомных заголовков ответов**:
  - `announce`: Отображение объявлений и важных уведомлений внутри приложения.
  - `support-url`: Прямые ссылки на техподдержку в деталях профиля.
  - `profile-update-interval`: Задание интервала автообновления подписки.
  - `x-hwid-limit`: Проверка лимитов устройств с выводом специального диалогового окна регистрации HWID.

### 💻 Десктопная интеграция и утилиты
- **Сворачивание в системный трей**: Работа приложения в фоновом режиме после закрытия главного окна.
- **Параметры автозапуска**: Настройка запуска вместе с системой (Auto-launch) и скрытого запуска в фоне (Silent-launch).
- **Глобальные горячие клавиши**: Назначение клавиатурных сочетаний для показа/скрытия окна, запуска/остановки VPN, переключения режимов и управления TUN-режимом.
- **Разблокировка UWP-приложений (Loopback)**: (Windows) Утилита для быстрого включения сетевого доступа к локальному хосту для приложений из Windows Store (UWP).
- **Отправка на ТВ (TV Sync)**: Удобная передача профилей конфигурации на Android TV / Smart TV через сканирование QR-кода или локальную сеть.
- **Инструменты диагностики**: Просмотр текущих запросов в реальном времени, управление списком активных соединений, удобный вывод логов с экспортом в файл и сброс всех настроек приложения.

---

## 🔧 Системные требования для ОС

### Windows

Приложение работает без повышения прав. Записывать `%PROGRAMDATA%\MeowClash\helper.token` могут SYSTEM и администраторы, группе Users разрешено чтение. Запросы без токена отклоняются, но другие локальные процессы с доступом к файлу тоже могут управлять службой. При ошибке авторизации перезапустите службу и при необходимости переустановите её.

### Linux
Для TUN нужны `setcap` и `getcap` из пакета libcap (`libcap2-bin` в Debian и Ubuntu). Приложение больше не выдаёт ядру права setuid root. Если они сохранились от старой установки, переустановите ядро перед включением TUN. Для NixOS используйте модуль ниже.

Перед запуском приложения обязательно установите необходимые системные библиотеки:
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

Если вы используете NixOS, вы можете воспользоваться предоставленным Flake и модулем NixOS.

Добавьте репозиторий во входные данные (inputs) вашего `flake.nix`:
```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    meowclash.url = "github:Loischsiy/MeowClash";
  };

  outputs = { self, nixpkgs, meowclash, ... }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      modules = [
        # Импорт модуля
        meowclash.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

Затем настройте программу в `configuration.nix`:
```nix
{
  # Включение программы и (опционально) режима TUN (настройка обертки с cap_net_admin для ядра)
  programs.meowclash = {
    enable = true;
    tunMode.enable = true; # Необходимо для работы режима TUN без прав root
  };
}
```

### Android
Поддерживается управление через сторонние инструменты автоматизации (например, Tasker) с помощью Intents (действий):
- **Запуск VPN**: `com.meowclash.app.action.START`
- **Остановка VPN**: `com.meowclash.app.action.STOP`
- **Переключение состояния**: `com.meowclash.app.action.TOGGLE`

---

## 📥 Скачать

Скачайте последние скомпилированные версии на страницах релизов:

<div>
  <a href="https://github.com/Loischsiy/MeowClash/releases"><img alt="Get it on GitHub" src="snapshots/get-it-on-github.svg" width="220px"/></a>
  <a href="obtainium://add/https://github.com/Loischsiy/MeowClash"><img alt="Get it on Obtainium" src="snapshots/get-it-on-obtainium.svg" width="220px"/></a><br>
  <a href="https://gitlab.com/Loischsiy/MeowClash/-/releases"><img alt="Get it on GitLab" src="snapshots/get-it-on-gitlab.svg" width="220px"/></a>
  <a href="https://gitverse.ru/Loischsiy/meowclash/releases"><img alt="Get it on GitVerse" src="snapshots/get-it-on-gitverse.svg" width="220px"/></a>
</div>

---

## 🛠️ Сборка из исходников

### Поддерживаемые платформы и архитектуры

| Платформа | Архитектуры | Результат сборки |
| --- | --- | --- |
| Android | ARMv7, ARM64, x86-64 | APK под каждую ABI + универсальный APK |
| Windows | x64, ARM64 | Установщик (`.exe`) + портативный ZIP |
| Linux | x64, ARM64 | DEB, RPM, AppImage, портативный `.tar.gz` |
| macOS | x64, ARM64 | DMG |
| iOS / iPadOS 15+ | ARM64, только реальные устройства | **Неподписанный** IPA — подписывать нужно самостоятельно |
| NixOS | `x86_64-linux`, `aarch64-linux` | Flake-пакет + модуль NixOS |

### Требования

1. **Flutter SDK** — `3.35.7` для Android, macOS и Linux x64; `3.44.1` для Windows ARM64 и iOS.
2. **Golang** — `1.24.0` (`1.26.0` для iOS-моста), нужен для сборки прокси-ядра.
3. **Windows**: **Rust** (для ARM64 добавьте цель `aarch64-pc-windows-msvc`), C++-инструментарий Visual Studio и **Inno Setup** с поддержкой ARM64.
4. **Android**: **Android SDK** и **NDK**, переменная окружения `ANDROID_NDK`.
5. **iOS**: **полный Xcode** (в одних Command Line Tools нет SDK iPhoneOS) и **CocoaPods**. Сборка под симулятор намеренно запрещена.

### Инструкция по сборке

1. **Клонируйте репозиторий:**
   ```bash
   git clone https://github.com/Loischsiy/MeowClash.git
   cd MeowClash
   ```

2. **Загрузите пакеты Flutter:**
   ```bash
   flutter pub get
   ```

3. **Сгенерируйте код (модели, провайдеры, локализация):**
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   flutter pub run intl_utils:generate
   ```

4. **Соберите приложение скриптом setup.dart:**
   ```bash
   dart setup.dart android                       # все ABI: универсальный + 3 отдельных APK
   dart setup.dart android --arch arm64          # одна ABI
   dart setup.dart windows --arch <arm64|amd64>
   dart setup.dart linux   --arch <arm64|amd64>
   dart setup.dart macos   --arch <arm64|amd64>
   dart setup.dart ios     --arch arm64          # неподписанный IPA в dist/
   ```

   Флаг `--out core` собирает только прокси-ядро. Для упаковки Windows и Linux дополнительно
   нужен `flutter_distributor` — скрипт клонирует его сам. Кросс-сборка Windows ARM64 с x64-хоста
   требует SDK, в котором ещё есть `--target-platform`; сборка на соответствующем хосте работает всегда.

### 📱 Подпись iOS

Публикуемый IPA **не подписан и не устанавливается напрямую**. Переподписать только внешнее
приложение недостаточно: встроенному `PacketTunnel.appex` нужен свой provisioning-профиль с
возможностями **Network Extensions (Packet Tunnel)** и **App Groups**.

1. Задайте уникальные `APP_BUNDLE_ID` и `APP_GROUP_ID` в `ios/Config/Identifiers.xcconfig`. Расширение использует `<APP_BUNDLE_ID>.PacketTunnel`.
2. Зарегистрируйте оба App ID и App Group в своей команде Apple Developer, включив **Network Extensions** и **App Groups** для обоих.
3. Создайте локальный `ios/Config/Signing.xcconfig` (в .gitignore) со строкой `DEVELOPMENT_TEAM = ВАШ_APPLE_TEAM_ID`.
4. Выполните `flutter pub get`, затем `dart setup.dart ios --arch arm64 --out core`, затем `cd ios && pod install`.
5. Откройте `ios/Runner.xcworkspace`, выберите реальное устройство, проверьте подпись у **обоих** таргетов и запустите или архивируйте сборку.

Никогда не коммитьте сертификаты, приватные ключи, provisioning-профили и `Signing.xcconfig`.

**Ограничения iOS:** нет kill switch, нет маршрутизации по приложениям и нет гарантии отсутствия
утечек. VPN-расширение живёт в жёстком лимите памяти (soft limit Go — 32 MiB), размер запроса ограничен
8 MiB, так что очень большие geodata или наборы правил система может выгрузить. Функции только для Android
(контроль доступа по приложениям, системный прокси, allow-bypass) недоступны, а отключение IPv6 лишь
убирает IPv6-маршруты — это не IPv6 kill switch.

---

## 🔄 Особенности форка и важные изменения

### Рефакторинг системы переопределения провайдеров (Май 2026 г.)
Пользовательская система переопределения заголовков `meowclash-*` была полностью удалена. Ранее эти настройки считывались только из HTTP-заголовков ответа сервера подписки (а не из тела YAML самого профиля), из-за чего локальное переопределение в YAML-файлах профилей не имело силы.

- **Сохранено и полностью функционирует**:
  - **Дешифрование подписок**: Заголовки `meowclash-password` и `meowclash-password-iterations` для нативной расшифровки защищенного base64-содержимого подписки.
  - **Служебные заголовки ответов**: `announce` (информационный баннер), `support-url`, `profile-update-interval` (частота автообновления профиля) и `x-hwid-limit` (окно лимита привязанных устройств).
- **Удаленные параметры (теперь полностью настраиваются пользователем вручную)**:
  `meowclash-settings`, `meowclash-hex`, `meowclash-widgets`, `meowclash-view`, `meowclash-custom`, `meowclash-androidsecure`, `meowclash-servicename`, `meowclash-servicelogo`, `meowclash-serverinfo`, `meowclash-globalmode`, `meowclash-denywidgets`, `meowclash-background`. Теперь настройки автозапуска, фонового оформления и тем оформления всегда под полным контролем пользователя.

---

## 🤝 Благодарности

- [FlClashX](https://github.com/pluralplay/FlClashX) — оригинальный проект, на основе которого создано данное приложение.
- [mihomo (ClashMeta)](https://github.com/MetaCubeX/mihomo) — высокопроизводительный прокси-движок, используемый в качестве ядра.
- Всем участникам, помогавшим с тестированием и локализацией приложения.

## 📄 Лицензия
Исходный код MeowClash распространяется на условиях свободной лицензии [GPL-3.0 License](LICENSE).

Лицензии сторонних компонентов — в [`LICENSES/`](LICENSES/): названия стран в `lib/common/ip_country_names.dart` взяты из [Unicode CLDR](LICENSES/unicode.txt).
