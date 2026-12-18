# SDF Addon for Godot 4x

Work in progress 🔥

## Building

The addon works without prebuilt TinyCC binaries. However, SDF-to-Mesh export will be unavailable until the native library is built.

First, make sure submodules are initialized:
```bash
git submodule update --init --recursive
```

<details>
<summary><strong><b>TinyCC</b> (Click to expand)</strong></summary>

### Linux

**Linux shared library (.so)**:

```bash
mkdir -p addons/sdf_byeng/bin /tmp/tcc_build
touch /tmp/tcc_build/config.h

gcc -shared -fPIC -O2 -DONE_SOURCE=1 -DTCC_VERSION=\"0.9.28\" \
  -I/tmp/tcc_build -Ithirdparty/tinycc thirdparty/tinycc/libtcc.c \
  -o addons/sdf_byeng/bin/libtcc.so -ldl -lpthread -lm

rm -rf /tmp/tcc_build
```

**Windows DLL - cross-compiling from Linux**:
```bash
mkdir -p addons/sdf_byeng/bin /tmp/tcc_build
touch /tmp/tcc_build/config.h

x86_64-w64-mingw32-gcc -shared -O2 \
  -DONE_SOURCE=1 -DLIBTCC_AS_DLL -DTCC_VERSION=\"0.9.28\" \
  -I/tmp/tcc_build -Ithirdparty/tinycc \
  thirdparty/tinycc/libtcc.c \
  -o addons/sdf_byeng/bin/libtcc.dll

rm -rf /tmp/tcc_build
```

Make sure `x86_64-w64-mingw32-gcc` is installed.

### Windows

Requires MinGW-w64.

Run in PowerShell from the project root:

```powershell
New-Item -ItemType Directory -Force addons/sdf_byeng/bin, $env:TEMP/tcc_build | Out-Null
New-Item -ItemType File -Force $env:TEMP/tcc_build/config.h | Out-Null

gcc -shared -O2 -DONE_SOURCE=1 -DLIBTCC_AS_DLL -DTCC_VERSION=\"0.9.28\" `
  -I"\$env:TEMP/tcc_build" -Ithirdparty/tinycc `
  thirdparty/tinycc/libtcc.c `
  -o addons/sdf_byeng/bin/libtcc.dll

Remove-Item -Recurse -Force \$env:TEMP/tcc_build
```

Make sure MinGW-w64 GCC is available in your PATH.

</details>

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
