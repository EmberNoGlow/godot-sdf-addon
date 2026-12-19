# SDF Addon for Godot 4x

Work in progress 🔥

## Building

Exporting an SDF scene to a 3D texture works out of the box. However, to export an SDF to a mesh, you need to build the TinyCC runtime environment and the mesh generator binary (`iso2m`), which is written in the Nim.

First, make sure submodules are initialized:

```bash
git submodule update --init --recursive
```

### Requirements

| Target | Dependencies |
| :--- | :--- |
| Common | `make` and [`nim`](https://nim-lang.org/install.html) (2.0+) |
| Linux | `gcc` |
| Linux Cross-compile | `x86_64-w64-mingw32-gcc`, `x86_64-w64-mingw32-ar` |
| Windows | MinGW-w64 (`gcc`, `ar`), `mingw32-make` |

### Linux

From the project root, run:

```bash
make
```

This builds `libtcc.so`, standalone runtime headers in `addons/sdf_byeng/runtime/`, and the `iso2m` binary in `addons/sdf_byeng/bin/`.

### Windows (Cross-compile from Linux)

```bash
make windows
```

This builds `libtcc.dll`, Windows runtime libraries, and `iso2m.exe` in `addons/sdf_byeng/bin/`.

### Windows

Ensure that `nim` is in your `PATH`.

```powershell
mingw32-make windows CC=gcc MINGW_CC=gcc MINGW_AR=ar BUILD_TMP="$env:TEMP/tcc_build"
```

### Other `make` targets

* `make tinycc-linux` / `make tinycc-win` - build only the TinyCC runtime
* `make iso2m-linux` / `make iso2m-win` - build only the `iso2m` mesher
* `make clean` - remove compiled `iso2m` binaries
* `make clean-all` - remove all generated `bin/`, `include/`, and `runtime/` dirs

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
