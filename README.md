# BlockIntents

A tiny injectable **iOS dylib** that **completely blocks the Intents framework**
for apps running inside [LiveContainer](https://github.com/LiveContainer) with
a personal developer certificate.

## Problem

Apps like WeChat use SiriKit classes (`INPreferences`, `INVocabulary`, and many
others) at launch. Those classes live in `Intents.framework` and require the
`com.apple.developer.siri` entitlement — which a free/personal certificate does
not grant. As soon as the app touches any SiriKit class, the framework throws
an Objective-C exception and the app crashes:

```
Use of the class <INPreferences: 0x…> from an app requires the entitlement
com.apple.developer.siri. Did you enable the Siri capability in your Xcode project?
```

Earlier attempts hooked individual selectors or `SecTaskCopyValueForEntitlement`,
but Intents has many entry points and can assert the entitlement directly inside
its classes, so those approaches kept leaking crashes.

## Solution

**Block the whole framework.**

`BlockIntents.dylib` registers a dyld image-load callback. Whenever
`Intents.framework` or `IntentsUI.framework` is loaded, it walks every class in
that image and replaces **every method that belongs to those classes** with a
safe no-op stub. The framework becomes an inert shell: any call the app makes
into Intents returns `nil`/`NO`/`0`/`void`, and the entitlement assertion is
never reached.

- Implemented in [`BlockIntents.m`](BlockIntents.m).
- Runtime only — we never link against `Intents`.
- Essential NSObject methods (`retain`, `release`, `alloc`, `class`, `isKindOfClass:`,
  etc.) are intentionally left alone so the runtime stays healthy.

## How it is built

GitHub Actions compiles `BlockIntents.m` on a macOS runner:

- `.github/workflows/build.yml` uses Xcode's iOS SDK.
- `make` produces `build/BlockIntents.dylib` (arm64).
- The dylib is uploaded as a **workflow artifact**, and, when you tag a release
  (`git tag v1.0.0`), attached to a **GitHub Release**.

### Build locally (on a Mac)

```bash
make                  # => build/BlockIntents.dylib  (arm64)
make clean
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
2. On your device, copy `BlockIntents.dylib` into LiveContainer's tweak
   directory. Create a “Tweak” folder in LiveContainer, open it, tap **Add**,
   select the dylib, then tap **Sign**.
3. Open the target app's settings (long-press the app), set its **Tweak
   Folder** to the folder you just created.
4. Launch the app. Every Intents/SiriKit call is now a no-op.

## License

MIT — see [LICENSE](LICENSE).

Use at your own risk. Bypassing signing restrictions may violate the app's
terms of service; you are responsible for how you use this.
