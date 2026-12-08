# Pragtical for Windows RT

An independent ARM32 port of the Pragtical code editor for Windows RT 8.1 on Surface RT. This fork follows the upstream Pragtical project. [Upstream Pragtical](https://github.com/pragtical/pragtical) · [Original README](README.upstream.md)

## Download

The latest release has an installer ZIP and a portable ZIP. Both require Windows RT 8.1 configured to run third-party ARM32 desktop applications. [Latest release](https://github.com/che5ya/pragtical-rt/releases/latest)

- **Installer** Extract the entire ZIP and run `setup.exe`. Open **Pragtical** from the Start screen.
- **Portable** Extract the ZIP to a writable folder and run `pragtical.exe`. Settings and plugins are stored in the adjacent `user` folder.

## Quick Build Guide

These commands use Debian 13 on an x86-64 host. Install the host build tools, the ARM Linux compiler and QEMU used to generate the LuaJIT Thumb-2 VM.

```sh
sudo apt update
sudo apt install build-essential ca-certificates cmake curl git ninja-build pkg-config \
  python3 python3-venv gcc-arm-linux-gnueabihf libc6-dev-armhf-cross \
  qemu-user unzip xz-utils zip

git clone --branch upstream/winrt-arm32 --single-branch https://github.com/che5ya/pragtical-rt.git
cd pragtical-rt
python3 -m venv build-rt-venv
. build-rt-venv/bin/activate
python -m pip install meson==1.12.0
```

Build the pinned LuaJIT runtime and cross-compile Pragtical with the SDL3 surface renderer, HTTPS support and Plugin Manager.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
git clone --branch v2.1 https://github.com/LuaJIT/LuaJIT.git build-rt-luajit-source
scripts/rt/build-luajit-thumb.sh "$toolchain" build-rt-luajit-source \
  arm-linux-gnueabihf-gcc qemu-arm /usr/arm-linux-gnueabihf build-rt-luajit

export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-rt --cross-file toolchains/windows-rt-armv7.ini \
  --cross-file build-rt-luajit/meson.ini --wrap-mode=forcefallback \
  --buildtype=debugoptimized -Dportable=true -Djit=true -Duse_system_lua=true \
  -Drenderer_backend=surface -Dnet=true -Dppm=true -Dopus:rtcd=disabled
meson compile -C build-rt
```

Package the editor, installer and runtime files in a ZIP for testing on Windows RT. The packager checks the certificate archive against the dependency lock.

```sh
ca_url=$(python3 -c 'import json; print(json.load(open("docs/rt/sources.lock.json"))["ca_bundle"]["url"])')
curl -fL "$ca_url" -o build-rt/ca-certificates.deb
scripts/rt/package-arm32-install.sh "$toolchain" build-rt build-rt/ca-certificates.deb \
  build-rt/pragtical-winrt-arm32-validation.zip --luajit build-rt-luajit
```

[Windows RT installation and validation guide](docs/rt/INSTALL.md) · [Build and device test status](docs/rt/STATUS.md)

## Bug Reports

Please open an issue in this fork if you find a Windows RT port bug. Include your device, Windows RT and Pragtical versions, the steps to reproduce the bug, and any error message. [Issues](https://github.com/che5ya/pragtical-rt/issues)

## Licenses

This project is free software. You can redistribute it and/or modify it under the terms of the MIT license. [LICENSE](LICENSE) · [Dependency licenses](licenses/licenses.md)

## Credits

pragtical-rt started as a fork of Pragtical, which comes from Lite XL and lite.

it was possible with help of ChatGPT 6.2 Sol AI.
