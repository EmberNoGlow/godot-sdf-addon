# Changelog

All notable changes to this project are documented in this file.

## Quick navigation
### 0.x
#### 0.1.x
- [0.1.1](#v011)
- [0.1.0](#v010)

## v0.1.1

**Release:** [v0.1.0](https://github.com/EmberNoGlow/godot-sdf-addon/releases/tag/v0.1.1)

### Added
- Added adaptive dual contouring and normal generation for native mesh baking.
- Improved native/editor logging and exposed additional baking parameters in the Inspector.
- Added icons and UX improvements for SDF nodes.
- Added 2D primitives, including 2D-to-3D conversion, Circle, and Rectangle support.
- Added the Mandelbulb fractal primitive and native `acos`, `atan`, and `log` functions.
- Added automated release workflows.

### Changed
- Updated README and build instructions.
- Added a contributing guide and synchronized documentation with the addon folder.
- Refined primitive parameter updates so shader state can reflect inspector changes.
- Refined node organization and removed obsolete primitive APIs and the Torus primitive.

### Fixed
- Improved smooth blending across multiple materials.
- Updated the demo scene and example configuration.

## v0.1.0

**Release:** [v0.1.0](https://github.com/EmberNoGlow/godot-sdf-addon/releases/tag/0.1.0)

### Added
- Initial public release of the Godot 4.4+ SDF addon.
- Added real-time SDF modeling nodes, primitive and modifier support, and editor integration.
- Added native C code generators and native mesh-baking utilities.
- Added Linux and Windows build support and release binaries.
- Added a Godot demo scene and usage/build documentation.

### Fixed
- Fixed the Windows native binary path.
- Fixed the Makefile compilation path for Windows.

