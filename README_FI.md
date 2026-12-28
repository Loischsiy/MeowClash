<div align="center">

<img src="assets/images/icon.png" alt="MeowClash Logo" width="100" height="100" />

# MeowClash

[![Downloads](https://img.shields.io/github/downloads/Loischsiy/MeowClash/total?style=flat-square&logo=github&color=b966cf)](https://github.com/Loischsiy/MeowClash/releases/)
[![Last Version](https://img.shields.io/github/release/Loischsiy/MeowClash/all.svg?style=flat-square&color=8c52ff)](https://github.com/Loischsiy/MeowClash/releases/)
[![License](https://img.shields.io/github/license/Loischsiy/MeowClash?style=flat-square&color=4296f4)](LICENSE)
[![Platform Support](https://img.shields.io/badge/platform-Android%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20iOS-e84393?style=flat-square)](#lataa)

[**English**](README.md) | **Suomi** | [**Русский**](README_RU.md) | [**Українська**](README_UK.md) | [**日本語**](README_JA.md) | [**简体中文**](README_ZH.md)

</div>

---

**MeowClash** on moderni, monipuolinen ja avoimen lähdekoodin usean käyttöjärjestelmän välityspalvelinasiakas, joka perustuu **ClashMeta (mihomo)** -ytimeen. Se tarjoaa tyylikkään Material You -käyttöliittymän välityspalvelinyhteyksien hallintaan, on täysin mainokseton ja toimii natiivisti Androidissa, Windowsissa, macOS:ssä, Linuxissa ja iOS:ssä.

*MeowClash on erinomaisen [FlClashX](https://github.com/pluralplay/FlClashX) -projektin haara.*

---

## 📸 Esikatselu

<p align="center"><sub>Avaa video täydessä laadussa napsauttamalla esikatselua.</sub></p>

### Työpöytä
<div align="center">
  <a href="snapshots/macos.mov"><img alt="MeowClash macOS:llä" src="snapshots/macos.webp" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a>
  <br><sub>macOS</sub>
  <br><br>
  <img alt="MeowClash Windowsilla" src="snapshots/desktop.gif" width="85%" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);">
  <br><sub>Windows</sub>
</div>

### Mobiili
<div align="center">
  <table>
    <tr>
      <th>Android</th>
      <th>iOS</th>
    </tr>
    <tr>
      <td><a href="snapshots/android.mp4"><img alt="MeowClash Androidilla" src="snapshots/android.webp" width="270" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
      <td><a href="snapshots/ios.mp4"><img alt="MeowClash iOS:llä" src="snapshots/ios.webp" width="300" style="border-radius: 8px; box-shadow: 0 4px 10px rgba(0,0,0,0.3);"></a></td>
    </tr>
  </table>
</div>

---

## 🎨 Keskeiset ominaisuudet

### ✨ Käyttöliittymä ja ulkoasu (Material You)
- **Material 3 -käyttöliittymä**: Selkeä, moderni ja mukautuva Surfboardista inspiroitu käyttöliittymä.
- **Dynaamiset teemat**: Useita väriteemoja (TonalSpot, Fidelity, Monochrome, Neutral, Vibrant, Expressive, Content, Rainbow, FruitSalad), jotka tukevat tummaa, vaaleaa ja puhtaan mustaa tilaa.
- **Mukautuva välitys ja sarakkeet**: Säädä asettelun tiheyttä (tiivis, tavallinen, väljä) ja ruudukon sarakkeiden määrää (1–4) laitteesi näytön koon mukaan.
- **Responsiivinen asettelu**: Saumaton siirtyminen mobiili- ja työpöytäasettelujen välillä.

### ⚙️ Välityspalvelinydin (ClashMeta / mihomo)
- **Tehokas ydin**: Käyttää tehokasta Go-pohjaista `mihomo`-ydintä.
- **Outlinen Shadowsocks-etuliitteet**: Clash YAML -määrityksissä ja tuoduissa `ss://`-linkeissä tuetaan TCP-suolan etuliitettä (`prefix`) ja UDP-suolan etuliitettä (`udp-prefix`). Etuliitteet edellyttävät AEAD-salausta eivätkä toimi `2022-blake3-*`-salausten kanssa. Outline `ssconf://`-käyttöavaimia ei voi tuoda suoraan; muunna ne ensin Clash YAML -profiiliksi.
- **Lähtevän liikenteen tilat**: Tukee `Rule`-, `Global`- ja `Direct`-reititystä.
- **Reaaliaikaiset tilastot**: Dynaamiset verkon nopeuskaaviot (lähetys/lataus) ja kokonaisliikenteen seuranta.
- **Välityspalveluntarjoajan hallinta**: Lajittele välityspalvelinsolmut viiveen, nimen tai oletusasetusten mukaan.
- **Samanaikaiset URL-testit**: 32 rinnakkaista viivetestiä Windowsissa, macOS:ssä ja Linuxissa, 10 Androidissa ja iOS:ssä; rajaa voi muuttaa asetuksissa, 0 poistaa sen.
- **Yhteyksien automaattinen sulkeminen**: Katkaise aktiiviset yhteydet automaattisesti vaihtaessasi välityspalvelinsolmua.
- **Välityspalvelinketjut (ketjutustila)**: Rakenna monivaiheisia ketjuja (sisääntulo → ulostulo), jotka reitittävät liikenteen usean välityspalvelimen kautta järjestyksessä `dialer-proxy`-asetuksella. Ota **ketjutustila** käyttöön suoraan Välityspalvelimet-sivulta, jotta kaikki liikenne kulkee valitun ketjun kautta tilaussääntöjen säilyessä ennallaan. Kun tila poistetaan käytöstä (tai kaikki ketjut poistetaan), sovellus palaa automaattisesti normaaliin tilaan.

### 🛡️ Verkko ja ytimen lisäasetukset
- **Järjestelmän välityspalvelin**: Ota järjestelmänlaajuiset välityspalvelinasetukset helposti käyttöön tai pois käytöstä Windowsissa ja macOS:ssä.
- **TUN-tila**: Reititä kaikki järjestelmätason verkkoliikenne virtuaalisen verkkosovittimen kautta (edellyttää järjestelmänvalvojan/root-oikeuksia).
- **Jaettu tunnelointi (käyttöoikeuksien hallinta)**: (Android) Lisää tietyt sovellukset sallittujen tai estettyjen listalle ja suodata järjestelmäsovellukset.
- **DNS-ohitus**: Mukauta nimipalvelimia, oletusnimipalvelimia, varapalvelimia ja välityspalvelimen nimipalvelimia sekä pakota DOH:n (DNS-over-HTTPS) HTTP/3-priorisointi.
- **Lähiverkkokäyttö (AllowLan)**: Salli muiden lähiverkon laitteiden muodostaa yhteys välityspalvelimesi kautta.
- **Ohitettavat toimialueet**: Määritä luettelo toimialueista, joiden tulee ohittaa järjestelmän välityspalvelin.
- **IPv6-tuki**: Ota IPv6-sisääntulevan liikenteen reititys kokonaan käyttöön tai pois käytöstä.
- **Vähän muistia käyttävä lataaja**: Ota Geo-tietokannoille käyttöön Go Low Memory -tila resurssien säästämiseksi.
- **Sivustojen saatavuus -widget**: Kojelaudan kortti, joka tarkistaa, ovatko Reddit, Gemini, Cloudflare ja muut palvelut tavoitettavissa nykyisen solmun kautta; estetyille sivustoille näytetään viiveen sijaan estokuvake ja ”Ei saatavilla”. Napauttamalla avautuu koko luettelo luokittain.
- **Ytimen tila -ikkuna**: Muistikortin napautus näyttää Go-muistin (varattu / palautettavissa %), goroutinet, keon objektit, sääntöjen, välityspalvelimien, ryhmien ja joukkojen määrät, käytössä olevat GEO-tietokannat sekä Flutter-kuoren ja ytimen RAM-käytön erikseen.

### ☁️ Synkronointi, salaus ja palveluntarjoajaominaisuudet
- **WebDAV-synkronointi**: Varmuuskopioi ja palauta asetukset ja profiilit etäyhteyden kautta.
- **Salattujen tilausten purku**: Pura base64-koodattuja salattuja tilauksia (AES-256-CBC, avain johdetaan PBKDF2:lla) mukautettujen `meowclash-password`- ja `meowclash-password-iterations`-otsakkeiden avulla.
- **Mukautettujen otsakkeiden käsittely**:
  - `announce`: Näyttää käyttäjille mukautettuja ilmoituksia.
  - `support-url`: Tarjoaa suorat tukilinkit profiilin tietoihin.
  - `profile-update-interval`: Pakottaa tietyn tilauksen automaattisen päivitysvälin.
  - `x-hwid-limit`: Näyttää laiterajoitusvaroituksia omalla laitteistotunnuksen rekisteröintivalintaikkunallaan.

### 💻 Työpöytäintegrointi ja lisätyökalut
- **Pienennys ilmaisinalueelle**: Sovellus jatkaa hiljaa taustalla, kun pääikkuna suljetaan.
- **Automaattisen käynnistyksen asetukset**: Määritä automaattinen suoritus, automaattinen käynnistys (käynnistys järjestelmän käynnistyessä) ja hiljainen käynnistys (käynnistys piilotettuna).
- **Yleiset pikanäppäimet**: Sido näppäinoikoteitä ikkunan näyttämiseen/piilottamiseen, VPN:n käynnistämiseen/pysäyttämiseen, välityspalvelintilojen vaihtamiseen ja TUN-tilan hallintaan.
- **UWP Loopback Unlocker**: (Windows) Työkalu loopback-verkkoyhteyden helppoon käyttöönottoon Windows Store (UWP) -sovelluksille.
- **Lähetä televisioon (TV-synkronointi)**: Jaa määritysprofiileja helposti Android TV:lle tai älytelevisioille QR-koodin skannauksella tai verkkosiirrolla.
- **Diagnostiikkatyökalut**: Reaaliaikainen pyyntöjen katselu, yhteystietojen hallinta, yksityiskohtainen lokikonsoli vientitoiminnolla ja asetusten tyhjennysvaihtoehdot.

---

## 🔧 Käyttöjärjestelmäkohtaiset vaatimukset

### Windows

Sovellus toimii tavallisilla käyttöoikeuksilla. SYSTEM ja järjestelmänvalvojat voivat kirjoittaa tiedostoon `%PROGRAMDATA%\MeowClash\helper.token`. Users-ryhmällä on lukuoikeus. Palvelu hylkää pyynnöt ilman tunnistetta, mutta muutkin paikalliset prosessit, jotka voivat lukea tiedoston, voivat ohjata palvelua. Jos todennus epäonnistuu, käynnistä palvelu uudelleen ja asenna se tarvittaessa uudelleen.

### Linux
TUN tarvitsee libcap-paketin työkalut `setcap` ja `getcap` (Debianissa ja Ubuntussa `libcap2-bin`). Sovellus ei enää myönnä ytimelle setuid root -oikeuksia. Jos vanhan asennuksen oikeudet ovat vielä voimassa, asenna ydin uudelleen ennen TUN-tilan käyttöönottoa. Käytä NixOS:ssä alla olevaa moduulia.

Varmista ennen sovelluksen käyttöä, että vaaditut järjestelmäkirjastot on asennettu:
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

Jos käytät NixOS:ää, voit käyttää mukana toimitettua Flake-syötettä ja NixOS-moduulia.

Lisää syöte `flake.nix`-tiedostoosi:
```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    meowclash.url = "github:Loischsiy/MeowClash";
  };

  outputs = { self, nixpkgs, meowclash, ... }: {
    nixosConfigurations.your-hostname = nixpkgs.lib.nixosSystem {
      modules = [
        # Tuo moduuli
        meowclash.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

Määritä sen jälkeen ohjelma `configuration.nix`-tiedostossasi:
```nix
{
  # Ota ohjelma ja halutessasi TUN-tila käyttöön (luo ytimelle capability-kääreen)
  programs.meowclash = {
    enable = true;
    tunMode.enable = true; # Vaaditaan, jotta TUN-tila toimii ilman root-oikeuksia
  };
}
```

### Android
Tukee hallintaa kolmansien osapuolten automatisointityökaluilla (kuten Tasker) Intentien avulla:
- **Käynnistä VPN**: `com.meowclash.app.action.START`
- **Pysäytä VPN**: `com.meowclash.app.action.STOP`
- **Vaihda VPN**: `com.meowclash.app.action.TOGGLE`

---

## 📥 Lataa

Lataa uusimmat esikäännetyt binäärit julkaisusivuilta:

<div>
  <a href="https://github.com/Loischsiy/MeowClash/releases"><img alt="Hae GitHubista" src="snapshots/get-it-on-github.svg" width="220px"/></a>
  <a href="obtainium://add/https://github.com/Loischsiy/MeowClash"><img alt="Get it on Obtainium" src="snapshots/get-it-on-obtainium.svg" width="220px"/></a><br>
  <a href="https://gitlab.com/Loischsiy/MeowClash/-/releases"><img alt="Hae GitLabista" src="snapshots/get-it-on-gitlab.svg" width="220px"/></a>
  <a href="https://gitverse.ru/Loischsiy/meowclash/releases"><img alt="Hae GitVersestä" src="snapshots/get-it-on-gitverse.svg" width="220px"/></a>
</div>

---

## 🛠️ Kääntäminen lähdekoodista

### Tuetut alustat ja arkkitehtuurit

| Alusta | Arkkitehtuurit | Tuotos |
| --- | --- | --- |
| Android | ARMv7, ARM64, x86-64 | ABI-kohtaiset APK:t + universaali APK |
| Windows | x64, ARM64 | Asennusohjelma (`.exe`) + siirrettävä ZIP |
| Linux | x64, ARM64 | DEB, RPM, AppImage, siirrettävä `.tar.gz` |
| macOS | x64, ARM64 | DMG |
| iOS / iPadOS 15+ | ARM64, vain fyysiset laitteet | **Allekirjoittamaton** IPA — allekirjoitus on tehtävä itse |
| NixOS | `x86_64-linux`, `aarch64-linux` | Flake-paketti + NixOS-moduuli |

### Esivaatimukset

1. **Flutter SDK** — `3.35.7` Androidille, macOS:lle ja Linux x64:lle; `3.44.1` Windows ARM64:lle ja iOS:lle.
2. **Golang** — `1.24.0` (`1.26.0` iOS-siltaa varten), tarvitaan välityspalvelinytimen kääntämiseen.
3. **Windows**: **Rust** (ARM64:lle lisää kohde `aarch64-pc-windows-msvc`), Visual Studion C++-työkaluketju ja **Inno Setup**, jossa on ARM64-tuki.
4. **Android**: **Android SDK** ja **NDK** sekä ympäristömuuttuja `ANDROID_NDK`.
5. **iOS**: **täysi Xcode** (pelkät Command Line Tools eivät sisällä iPhoneOS-SDK:ta) ja **CocoaPods**. Simulaattorikäännökset hylätään.

### Käännösvaiheet

1. **Kloonaa repositorio:**
   ```bash
   git clone https://github.com/Loischsiy/MeowClash.git
   cd MeowClash
   ```

2. **Hae Flutter-paketit:**
   ```bash
   flutter pub get
   ```

3. **Generoi koodi (mallit, providerit ja lokalisointi):**
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   flutter pub run intl_utils:generate
   ```

4. **Käännä sovellus setup.dart-skriptillä:**
   ```bash
   dart setup.dart android                       # kaikki ABI:t: universaali + 3 erillistä APK:ta
   dart setup.dart android --arch arm64          # yksi ABI
   dart setup.dart windows --arch <arm64|amd64>
   dart setup.dart linux   --arch <arm64|amd64>
   dart setup.dart macos   --arch <arm64|amd64>
   dart setup.dart ios     --arch arm64          # allekirjoittamaton IPA hakemistoon dist/
   ```

   Lippu `--out core` kääntää vain välityspalvelinytimen. Windowsin ja Linuxin paketointi tarvitsee
   lisäksi `flutter_distributor`-kloonin, jonka skripti hakee puolestasi. Windows ARM64:n
   ristiinkääntäminen x64-koneella vaatii SDK:n, joka yhä hyväksyy `--target-platform`-lipun;
   vastaavalla koneella kääntäminen toimii aina.

### 📱 iOS-allekirjoitus

Julkaistu IPA on **allekirjoittamaton eikä asennu suoraan**. Pelkän ulomman sovelluksen
uudelleenallekirjoitus ei riitä: upotettu `PacketTunnel.appex` tarvitsee oman provisioning-profiilin,
jossa on **Network Extensions (Packet Tunnel)**- ja **App Groups** -ominaisuudet.

1. Aseta yksilölliset `APP_BUNDLE_ID` ja `APP_GROUP_ID` tiedostoon `ios/Config/Identifiers.xcconfig`. Laajennus käyttää tunnusta `<APP_BUNDLE_ID>.PacketTunnel`.
2. Rekisteröi molemmat App ID:t ja App Group Apple Developer -tiimiisi ja ota **Network Extensions** ja **App Groups** käyttöön molemmille.
3. Luo paikallinen `ios/Config/Signing.xcconfig` (gitignoressa), jossa on rivi `DEVELOPMENT_TEAM = SINUN_APPLE_TEAM_ID`.
4. Aja `flutter pub get`, sitten `dart setup.dart ios --arch arm64 --out core` ja lopuksi `cd ios && pod install`.
5. Avaa `ios/Runner.xcworkspace`, valitse fyysinen laite, tarkista allekirjoitus **molemmissa** kohteissa ja aja tai arkistoi.

Älä koskaan committaa varmenteita, yksityisiä avaimia, provisioning-profiileja tai `Signing.xcconfig`-tiedostoa.

**iOS-rajoitukset:** ei kill switchiä, ei sovelluskohtaista reititystä eikä takuuta vuotojen estosta.
VPN-laajennus toimii tiukassa muistibudjetissa (Gon pehmeä raja 32 MiB) ja pyyntöjen katto on 8 MiB, joten
järjestelmä voi lopettaa hyvin suuret geodata- tai sääntöjoukot. Vain Androidille tarkoitetut ominaisuudet
(sovelluskohtainen pääsynhallinta, järjestelmän välityspalvelin, allow-bypass) eivät ole käytettävissä, ja
IPv6:n poistaminen käytöstä vain poistaa IPv6-reitit — se ei ole IPv6:n kill switch.

---

## 🔄 Haaran tausta ja tärkeät muutokset

### Palveluntarjoajaohitusjärjestelmän uudistus (toukokuu 2026)
Mukautettu `meowclash-*`-ohitusjärjestelmä poistettiin kokonaan. Aiemmin nämä asetukset luettiin vain tilauksen HTTP-**vastausotsakkeista** (eikä profiilin YAML-rungosta), joten profiilien YAML-ohitukset eivät toimineet.

- **Säilytetty ja täysin toimiva**:
  - **Tilauksen salauksen purku**: Otsakkeet `meowclash-password` ja `meowclash-password-iterations` purkavat edelleen salatut base64-tilauskuormat natiivisti.
  - **Erityiset vastausotsakkeet**: `announce` (ilmoituspalkki), `support-url`, `profile-update-interval` (automaattisen päivitystiheyden hallinta) ja `x-hwid-limit` (laiterajoituksen valintaikkuna).
- **Poistetut asetukset (ovat nyt täysin käyttäjän hallittavissa asetuksissa)**:
  `meowclash-settings`, `meowclash-hex`, `meowclash-widgets`, `meowclash-view`, `meowclash-custom`, `meowclash-androidsecure`, `meowclash-servicename`, `meowclash-servicelogo`, `meowclash-serverinfo`, `meowclash-globalmode`, `meowclash-denywidgets`, `meowclash-background`. Käyttäjät hallitsevat nyt itse sovelluksen käynnistystapaa, tausta-asetuksia ja teemoja.

---

## 🤝 Kiitokset

- [FlClashX](https://github.com/pluralplay/FlClashX) — Alkuperäinen projekti, johon tämä sovellus perustuu.
- [mihomo (ClashMeta)](https://github.com/MetaCubeX/mihomo) — Tehokas välityspalvelinydin.
- Kaikki sovelluksen testaamiseen ja kääntämiseen osallistuneet.

## 📄 Lisenssi
MeowClash on avoimen lähdekoodin ohjelmisto ja julkaistu [GPL-3.0-lisenssillä](LICENSE).

Kolmansien osapuolten lisenssit ovat hakemistossa [`LICENSES/`](LICENSES/): maiden nimet tiedostossa `lib/common/ip_country_names.dart` ovat [Unicode CLDR](LICENSES/unicode.txt) -dataa.
