# BlockIntents

A tiny injectable **iOS dylib** that stops WeChat from crashing when it runs
inside [LiveContainer](https://github.com/LiveContainer) with a personal
developer certificate.

## Problem

WeChat queries the `com.apple.developer.siri` entitlement at launch. That is a
**restricted** entitlement, normally only granted to apps signed by a paid
Apple Developer Program account. A free *personal* developer certificate does
not include it, so WeChat's runtime check fails in an unexpected way and the
app crashes before the UI appears.

## Solution

`BlockIntents.dylib` hooks the Security framework's entitlement lookup
(`SecTaskCopyValueForEntitlement` and `SecTaskCopyValueForEntitlementWithError`)
using [fishhook](https://github.com/facebook/fishhook). For every query whose
entitlement name exactly matches an entry in the blocklist — by default
`com.apple.developer.siri` — the tweak returns `NULL` (treating it as "missing").
WeChat then runs its own graceful fallback instead of hitting the signing
mismatch crash.

You can extend the blocklist in [`BlockIntents.c`](BlockIntents.c) — e.g. add
`com.apple.developer.homekit`, `com.apple.developer.networking.networkextension`
— and rebuild.

## How it is built

GitHub Actions compiles `BlockIntents.c` on a macOS runner:

- `.github/workflows/build.yml` uses Xcode's iOS SDK (no Theos required).
- `make` produces `build/BlockIntents.dylib` (arm64).
- The dylib is uploaded as a **workflow artifact**, and, when you tag a release
  (`git tag v1.0.0`), attached to a **GitHub Release**.

### Build locally (on a Mac)

```bash
make                  # => build/BlockIntents.dylib  (arm64)
make ARCHS="arm64" clean
```

### Target architectures

`ARCHS ?= arm64` covers every modern iPhone that LiveContainer supports.
arm64e (`ARCHS="arm64 arm64e"`) needs the special arm64e toolchain, which the
GitHub Actions runner does not reliably provide, so it is left out by default.

> The build output is intentionally **unsigned** — LiveContainer injects it via
> its dylib loader, so it must not carry a conflicting signature.

## How to install into LiveContainer (LiveContainer 2.x)

1. On the **Actions** tab of this repo, open the latest `Build BlockIntents`
   run and download the `BlockIntents.dylib` artifact.
   (Or, if a release exists, grab the `.dylib` from the Release assets.)
2. On your device, copy `BlockIntents.dylib` into LiveContainer's Documents
   directory, e.g.:
   `Documents/AppData/.../WeChat/` or wherever your LiveContainer stores
   per-app injected dylibs.
3. In LiveContainer, open the WeChat app **Settings**, enable **dylib
   injection**, and set the path to `BlockIntents.dylib`.
4. Relaunch WeChat. It should now start without the Siri-entitlement crash.

Exact paths/UI vary by LiveContainer version — refer to the LiveContainer guide
for the dylib injection lookup directory on your install.

## License

- `BlockIntents.c` / `Makefile` — MIT (see [LICENSE](LICENSE)).
- `fishhook/` — Facebook, BSD (see file headers).

Use at your own risk. Bypassing signing restrictions may violate the app's
terms of service; you are responsible for how you use this.
