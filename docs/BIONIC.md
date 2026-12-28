# Experimental Android bionic (Termux) build

This fork builds `libandroid_runtime.so` (SDK 36) against the Android NDK
(aarch64, API 36) so Robolectric's native runtime can load in a Termux JVM on
an Android device. Upstream builds only for Linux glibc (x86_64 and arm64);
those libraries need `libdl.so.2`/`libc.so.6`, which bionic does not provide.

## Build (GitHub Actions)

`.github/workflows/bionic.yml` runs on an x86_64 Ubuntu 26.04 container:

1. `host-tools`: fetches the pinned AOSP sources, builds glibc x86_64
   `aidl`, `aidl-cpp`, `sysprop_cpp`, `aprotoc`, and uploads them as
   `bionic-host-tools-bin`.
2. `bionic`: downloads Android NDK r30 LLVM, installs Rust 1.83.0 for the host
   and `aarch64-linux-android`, cross-compiles `libandroid_runtime.so` with
   `cmake/toolchain-android-bionic.cmake`, and uploads
   `bionic-libandroid_runtime-sdk36` containing `lib/libandroid_runtime.so`
   and `rustlibs/librustlibs.a`.

## Changes over upstream

- `cmake/toolchain-android-bionic.cmake`: NDK clang/sysroot, static libc++,
  `-U__ANDROID__` (host code paths), `-D__BIONIC_HOST_BUILD__=1`.
- `cmake/ra64_link_policy.cmake`: bionic link branch using NDK `libc++_static`,
  `-Bsymbolic-functions`, `--undefined-version` for libc's system-property
  symbols.
- `tools/soong_flags.py`, `tools/bp2rust.py`, `tools/bp2cmake.py`: bionic
  target triple, `aarch64-linux-android` Rust stdlib, no `-lpthread`/`-lrt`/
  `-static-libgcc`, relaxed clang-21 warnings.
- `patches/frameworks/native/0001-bionic-allow-ndk-sysroot.patch`: allows
  `libbinder_ndk` to build with the NDK sysroot.
- `patches/system/logging/0001-bionic-host-logger.patch`: keeps liblogger on
  its `env_logger` path when the Rust target is android.
- `patches/system/libbase/0001-bionic-host-properties.patch`: compiles
  libbase's in-process property map on bionic with lazy initialization so
  Robolectric can set `ro.*` properties (e.g. `ro.hyphen.data.dir`) and internal
  calls bind to it through `-Bsymbolic-functions`.

## Using the artifact on Termux

Replace the native library inside the cached Robolectric android-all jar (the
same jar Robolectric 4.19-beta-1 uses for SDK 36):

```sh
jar=~/.cache/composeai/robolectric-deps/android-all-instrumented-16-robolectric-13921718-2-i7.jar
# extract lib/libandroid_runtime.so from bionic-libandroid_runtime-sdk36 zip
python3 - <<'PY'
import os, zipfile
jar = os.path.expanduser("~/.cache/composeai/robolectric-deps/android-all-instrumented-16-robolectric-13921718-2-i7.jar")
lib = open(os.path.expanduser("~/libandroid_runtime.so"), "rb").read()
tmp = jar + ".new"
with zipfile.ZipFile(jar) as zin, zipfile.ZipFile(tmp, "w", allowZip64=True) as zout:
    for item in zin.infolist():
        data = lib if item.filename == "native/linux/aarch64/libandroid_runtime.so" else zin.read(item.filename)
        zi = zipfile.ZipInfo(item.filename, date_time=item.date_time)
        zi.compress_type = zipfile.ZIP_DEFLATED
        zi.external_attr = item.external_attr
        zout.writestr(zi, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=1)
os.replace(tmp, jar)
PY
rm -rf "$PREFIX/tmp/robolectric-nativeruntime-assets/library-linux-aarch64-"*
android-simulator --sdk 36 --headless
```

Keep a backup of the original jar if you may need the stock glibc library
again. The simulator launcher (`sdk: 36`) works after this; a session that
starts the phone home screen renders and accepts taps.

## Verified

- `System.load("<artifact>/lib/libandroid_runtime.so")` on Termux's
  OpenJDK 21 (Android 16, bionic) succeeds.
- `android-simulator` 1.31 with SDK 36 boots `PhoneHome`, opens the app drawer
  and takes a rendered screenshot.
- The Termux app APK launches `com.termux.app.TermuxActivity`.

## Limitations

- Only SDK 36 is built here (Robolectric 4.19-beta-1's SDK 36 jar). The default
  SDK 37 needs its own build and matching `android-all` jar.
- APK-bundled native libraries (`.so`) are still unsupported on arm64 hosts;
  only the Robolectric native runtime is now bionic.
- The bionic build targets API 36 (Android 16); it needs an Android 16+ device.
