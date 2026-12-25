# SDF Addon for Godot 4.4+

A real-time SDF modeling addon for Godot 4. Create and edit 3D shapes directly in the editor using mathematical functions.

https://github.com/user-attachments/assets/f1ecf30e-d954-404d-82e5-c785d49839a3

Work in progress. Bugs and missing features are possible!

| What? | Where? |
| :--- | :--- |
| Find a bug? Suggest an improvement? Offer honest criticism? | 👉 [Issues](https://github.com/EmberNoGlow/godot-sdf-addon/issues) |
| Fixed a bug? Created a new primitive? Want to help with the documentation? | 👉 [Pull Requests](https://github.com/EmberNoGlow/godot-sdf-addon/pulls) |
| Want to help with the project's development? | 🙏 [Contributing Guide](https://github.com/EmberNoGlow/godot-sdf-addon/blob/main/CONTRIBUTING.md) |
| Want to see a devlog? | 😄 Head over to [BlueSky](https://bsky.app/profile/embernoglow.bsky.social)! |

Star the repository so that others can find it more easily! ✨

## Download

Download the latest version from [Releases](https://github.com/EmberNoGlow/godot-sdf-addon/releases).

The archive already includes all required binaries (currently available for Windows and Linux only). All binaries are built for the x86_64 architecture.

I haven't figured out how to build the macOS binaries yet, so any help with that would be greatly appreciated.

---

## Usage

Every SDF scene starts with an `SDFModel` node. It acts as the root of your SDF scene and handles rendering the resulting geometry using a built-in shader.

Add SDF primitives as children of `SDFModel` to start building your model. Available primitives include: `SDFBox`, `SDFSphere`, `SDFTorus` and others.

For an example, check out `demo.tscn`.

### Boolean Operations
Each primitive supports three boolean operations:

- **Union**
- **Subtraction**
- **Intersection**

You can also adjust the *blending smoothness*.

### Groups
Use `SDFGroup` to organize your geometry into groups.

### Modifiers
Modifiers can be added as children of SDF nodes.

Available modifiers:

- **Repeat**
- **Twist**
- **Mirror**
- And much more in the future!

---

## Building from source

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
