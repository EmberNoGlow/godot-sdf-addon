# Help develop the plugin!

Here you can find essential information regarding:

- [Pull Requests](#prs)
- [Commits](#commits)
- [Code Style](#code-style)

---

- Pull Requests: [click here](https://github.com/EmberNoGlow/godot-sdf-addon/pulls)
- Issues: [click here](https://github.com/EmberNoGlow/godot-sdf-addon/issues)

The repository setup is already described in the README.

## PRs

Briefly describe:
- what you did
- what problem you solved
- what feature you added and why.

Please do not make radical changes to the project structure or to existing, functional code. If you would like to propose a major change or fix, please discuss it in the [issues](https://github.com/EmberNoGlow/godot-sdf-addon/issues) first.

## Commits

Use clear names, and if a name isn't enough, provide a description. Always specify the category and scope of a change before its description.


| Category | Description |
| --- | --- |
| feat(core) | Improvements related to the plugin's `src/core` directory-specifically, core classes such as `SDFModel`, `SDFGroup`, and `SDFPrimitive`. |
| feat(native) | Improving the Nim project `iso2m`, located in `src/native` |
| feat(editor) | UX-related plugin improvements: for example, adding descriptions for `@export` variables and creating more fancy-looking buttons. |
| fix(core) | Fixing bugs in `src/core` |
| fix(native) | Fixing bugs in `src/native` |
| add(primitive) | Add a new primitive class. |
| add(assets) | Add assets – icons, PNGs, idk |
| chore | Work that isn't very interesting but is nonetheless useful - for example, updating docs. |


### Commit Examples

- `feat(core): add support for custom SDF materials`
- `fix(native): fix the order of normals`
- `add(primitive): implement box primitive`
- `chore: update documentation`

## Code style

- Don't use comments to explain the obvious. 
- Write your comments in English, and use clear names for variables, functions, and all that other stuff.

In short, follow the official Godot [style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html) (though, to be honest, I don't really follow it myself lol).
