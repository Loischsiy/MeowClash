# CI, toolchain versions and release

Router: `AGENTS.md`.

## Languages / tool versions (CI is the source of truth)

**Two Flutter versions and two Go versions coexist — check the workflow you are touching.**

| Tool    | CI version | Notes |
|---------|------------|-------|
| Flutter | **3.35.7** + **3.44.1** | `3.35.7` (`channel: stable`) for the legacy Android/macOS/Linux-x64 jobs in `build.yaml` and `release-all.yaml`. `3.44.1` for Windows ARM64, iOS and everything in `platform-checks.yaml`. So no PR check compiles with 3.35.7: an API added later (e.g. `SliverReorderableList.onReorderItem`, 3.41) passes the checks and breaks only those builds; keep the older API (`// ignore: deprecated_member_use`). ARM/iOS hosts use `channel: master` because no stable host archive exists — that is a pinned checkout mechanism, not "track master". |
| Go      | **1.24.0** + **1.26.0** | `1.24.0` in `build.yaml`; `1.26.0` in `platform-checks.yaml` and the iOS job of `release-all.yaml`. The mihomo version itself always comes from `core/constant/version.go`, never from the toolchain. |
| Rust    | latest     | `services/helper/` is a Cargo project. |
| Java    | 17         | CI uses Temurin 17 for Android builds. |
| Android NDK | latest | Must set `ANDROID_NDK` for Android builds. |
| Nix     | nixpkgs unstable | `flake.nix` packages Linux builds and exposes a NixOS module. |

## Workflows

- `.github/workflows/platform-checks.yaml` — **the test workflow and the gate**. Runs on PRs touching
  `core/**`, `lib/**`, `ios/**`, `native/**`, `scripts/**`, `test/**`, `setup.dart` or
  `.github/workflows/**`, plus manual dispatch. It builds and runs the real native JS bridge on Windows
  and Linux (x64 + ARM64), cross-builds the desktop Go cores, runs `flutter analyze`, `flutter test`,
  the Python tests and `flutter test test/desktop_native_js_test.dart`, and compiles both iOS targets
  unsigned on a macOS/Xcode runner. There is no `test.yaml`.
- `.github/workflows/windows-netstate-check.yaml` — runs Cargo tests, token ACL checks with Windows
  PowerShell 5.1, Go socket tests and vet, and read-only diagnostics on `windows-2022`. Manual `live_dns_test`
  builds the core and console helper. `scripts/windows_netstate_live_test.ps1` restores the original
  DNS in `finally`; `test/windows_netstate_tun.ps1` uses a temporary `PROGRAMDATA` for the helper,
  checks normal TUN stop, kills the test core and restarts the helper to verify a single boot recovery.
  If the test adapter is virtual or there are multiple physical adapters, the test seeds a v1 lock
  for that adapter only. Production capture still selects physical adapters.
- `.github/workflows/build.yaml` — manual `workflow_dispatch` for individual platforms. Its `upload` job
  requires a push and is inactive with the current triggers.
- `.github/workflows/release-all.yaml` — publishes on `v*` tags or manual `workflow_dispatch`.
- `.github/workflows/nixos.yaml` — NixOS verification. Runs on pushes/PRs touching Nix-relevant paths,
  weekly on a schedule, and on manual dispatch.
  - Job `eval`: `nix flake check --no-build` + `checks.x86_64-linux.nixos-module-eval`. Fast, should
    always be green.
  - Job `build`: frees runner disk space, enables KVM, builds `.#core` and `.#meowclash`, then runs
    `checks.x86_64-linux.nixos-vm`. Dispatch with `skip_vm_test: true` to skip the VM stage.
  - There is no binary cache configured, so `build` compiles Flutter and Go from source and is slow.
    Adding a Cachix cache is the obvious speedup.

## Release

- CI clones `flutter_distributor` fresh each run (`plugins/flutter_distributor` is gitignored).
- Artifacts are uploaded to GitHub Releases and GitLab Releases. The READMEs also advertise a
  **GitVerse** page (`https://gitverse.ru/Loischsiy/meowclash/releases`), but **no workflow publishes
  there** — it is a manual mirror. If you automate it, add the step next to `Publish GitLab release` in
  `release-all.yaml`.
- Release notes are rendered from `.github/release_template.md` by both `build.yaml` and
  `release-all.yaml` via `sed "s|VERSION|$version|g"`, so the literal `VERSION`/`vVERSION` placeholders
  must stay in the template. It links one download badge per published asset; when packaging adds or
  drops a file, update the template and `RELEASE_ASSETS` in `test/test_release_assets.py`.
- Pin `uses:` to a full commit SHA and keep its upstream version in a trailing comment.
- `scripts/rename_release_assets.py` generates `SHA256SUMS` after normalizing filenames and refreshes
  existing `.sha256` sidecars. Both upload jobs run `sha256sum --check SHA256SUMS` from `dist`.
- The changelog is auto-generated from commits between tags.
