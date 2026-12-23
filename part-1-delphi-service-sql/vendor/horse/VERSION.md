# Vendored Horse

- Upstream: <https://github.com/HashLoad/horse>
- Tag: `3.3.17`
- Commit: `4057d780a2ee9cda146c9ae2a1db702953892633`
- License: MIT (see [`LICENSE`](LICENSE))
- Vendored contents: unmodified `src/` tree from the tag above (Horse source plus its bundled Indy/Console provider units).
- Compatibility: verified in this repository with Embarcadero Delphi compiler **31.0** (Win32 target, BDS 18.0 installation). Horse's own compiler support table lists Delphi 10.1 Berlin (compiler 31.0) as supported.
- Build note: no Boss/global installation or network access is required. `TaskManager.Service.dproj` (and test projects that compile the host) point their relative `DCC_UnitSearchPath` at `vendor\horse\src`.
