# BlockIntents

A tiny injectable **iOS dylib** that stops WeChat (and similar apps) from
crashing when they use SiriKit classes inside
[LiveContainer](https://github.com/LiveContainer) with a personal developer
certificate.

## Problem

WeChat touches SiriKit classes such as `INPreferences` / `INVocabulary` at
startup. Using those classes **requires** the `com.apple.developer.siri`
entitlement, which is only granted to apps signed by a paid Apple Developer
Program account. A free/personal certificate does not include it, so the iOS
`Intents` framework throws an Objective-C exception (`objc_exception_throw`)
the instant the class is used, and the app crashes before the UI appears:

```
Use of the class <INPreferences: 0x…> from an app requires the entitlement
com.apple.developer.siri. Did you enable the Siri capability in your Xcode project?
```

> Note: this crash is **not** a `SecTaskCopyValueForEntitlement` lookup — the
> Intents framework asserts the entitlement directly inside the class. A v1 of
> this tweak that hooked that SPI did **not** prevent the crash; the working
> approach is the Method-Swizzling described below.

## Solution

`BlockIntents.dylib` uses **Objective-C Method Swizzling** to replace the
SiriKit entry points that WeChat calls (`sharedPreferences`,
`sharedVocabulary`, `siriAuthorizationStatus`, `init`, …) with safe stub
implementations that return `nil`/inert objects. Because the stub returns
before the real Intents implementation runs, the entitlement assertion is
never reached and no exception is thrown.

- Implemented in [`BlockIntents.m`](BlockIntents.m).
- Runtime only — we never link against `Intents`, and the stubs are injected
  ephemerally, so compilation needs nothing but Foundation.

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
4. Launch the app. The SiriKit crash should be gone.

If another class starts throwing a similar entitlement exception, add the new
class name / selector to the constructor in `BlockIntents.m` and rebuild.

## License

MIT — see [LICENSE](LICENSE).

Use at your own risk. Bypassing signing restrictions may violate the app's
terms of service; you are responsible for how you use this.
