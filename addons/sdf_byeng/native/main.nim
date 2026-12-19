import src/math3d
import src/sdf
import src/gradients
import src/hermite
import src/qef
import src/mesh
import src/contouring
import src/obj_export
import src/elastic

import src/runtime_c
import std/[json, os]

# GODOT SDF RUNTIME

type
  SDFBounds* = object
    transform*: array[16, cfloat]
    size*: Vec3
    enabled*: bool

proc getAddonDir(): string =
  getAppDir().parentDir()

let
  ADDON_DIR = getAddonDir()
  DATA_DIR = ADDON_DIR / "data"
  RUNTIME_DIR = ADDON_DIR / "runtime"

  C_PATH = DATA_DIR / "generated.c"
  JSON_PATH = DATA_DIR / "generated.json"
  OUT_OBJ_PATH = DATA_DIR / "exported.obj"

var sdfContext: SDFContext
var sdfBounds: SDFBounds

# LOAD GODOT PARAMETERS

proc loadParameters(ctx: SDFContext, path: string) =
  let root = parseFile(path)

  proc readFloats(key: string): seq[cfloat] =
    if not root.hasKey(key):
      raise newException(IOError, "Missing JSON field: " & key)

    for value in root[key]:
      result.add(value.getFloat().cfloat)

  ctx.invTransforms = readFloats("inv_transforms")
  ctx.data = readFloats("data")
  ctx.smoothness = readFloats("smoothness")

  ctx.grpInvTransforms = readFloats("grp_inv_transforms")
  ctx.grpTransforms = readFloats("grp_transforms")

  ctx.modData = readFloats("mod_data")
  ctx.modInvTransforms = readFloats("mod_inv_transforms")
  ctx.modTransforms = readFloats("mod_transforms")

proc loadBounds(path: string): SDFBounds =
  let root = parseFile(path)
  let bounds = root["bounds"]

  result.enabled = bounds["enabled"].getBool()

  let transform = bounds["transform"]
  for i in 0 ..< 16:
    result.transform[i] = transform[i].getFloat().cfloat

  let size = bounds["size"]

  result.size = vec3(
    size[0].getFloat().float32,
    size[1].getFloat().float32,
    size[2].getFloat().float32
  )

proc loadSettings(path: string, worldBounds: tuple[minBounds: Vec3, maxBounds: Vec3]): tuple[dc: DCSettings, elastic: ElasticSettings] =
  let root = parseFile(path)
  let cfg = root.getOrDefault("settings")

  if cfg.isNil:
    result.dc = DCSettings(
      resolution: 128,
      minBounds: worldBounds.minBounds,
      maxBounds: worldBounds.maxBounds,
      bisectionIterations: 16,
      gradientEpsilon: 0.0001'f32,
      qefRegularization: 0.000001
    )
    result.elastic = ElasticSettings(
      iterations: 8,
      relaxation: 0.25'f32,
      gradientEpsilon: 0.0001'f32,
      projectionIterations: 2,
      featureCos: 0.75'f32,
      featureScale: 0.05'f32
    )
    return

  result.dc = DCSettings(
    resolution: cfg{"resolution"}.getInt(128),
    minBounds: worldBounds.minBounds,
    maxBounds: worldBounds.maxBounds,
    bisectionIterations: cfg{"bisection_iterations"}.getInt(16),
    gradientEpsilon: cfg{"gradient_epsilon"}.getFloat(0.0001).float32,
    qefRegularization: cfg{"qef_regularization"}.getFloat(0.000001)
  )

  result.elastic = ElasticSettings(
    iterations: cfg{"elastic_iterations"}.getInt(8),
    relaxation: cfg{"elastic_relaxation"}.getFloat(0.25).float32,
    gradientEpsilon: cfg{"gradient_epsilon"}.getFloat(0.0001).float32,
    projectionIterations: cfg{"projection_iterations"}.getInt(2),
    featureCos: cfg{"feature_cos"}.getFloat(0.75).float32,
    featureScale: cfg{"feature_scale"}.getFloat(0.05).float32
  )


# GODOT SDF -> NIM SDF CALLBACK

proc sceneSdf*(p: Vec3): float32 =
  let hit = sdfContext.evaluate([
    p.x.cfloat,
    p.y.cfloat,
    p.z.cfloat
  ])

  hit.dist


# MAIN

proc calculateWorldBounds(bounds: SDFBounds): tuple[
  minBounds: Vec3,
  maxBounds: Vec3
] =
  let half = bounds.size * 0.5'f32

  let corners = [
    vec3(-half.x, -half.y, -half.z),
    vec3( half.x, -half.y, -half.z),
    vec3(-half.x,  half.y, -half.z),
    vec3( half.x,  half.y, -half.z),
    vec3(-half.x, -half.y,  half.z),
    vec3( half.x, -half.y,  half.z),
    vec3(-half.x,  half.y,  half.z),
    vec3( half.x,  half.y,  half.z)
  ]

  result.minBounds = vec3(
    Inf.float32,
    Inf.float32,
    Inf.float32
  )

  result.maxBounds = vec3(
    NegInf.float32,
    NegInf.float32,
    NegInf.float32
  )

  for corner in corners:
    let world = transformPoint(bounds.transform, corner)

    result.minBounds.x = min(result.minBounds.x, world.x)
    result.minBounds.y = min(result.minBounds.y, world.y)
    result.minBounds.z = min(result.minBounds.z, world.z)

    result.maxBounds.x = max(result.maxBounds.x, world.x)
    result.maxBounds.y = max(result.maxBounds.y, world.y)
    result.maxBounds.z = max(result.maxBounds.z, world.z)

when isMainModule:

  echo "======================================"
  echo "       GODOT SDF -> NIM ENGINE"
  echo "======================================"

  echo "\n[1/5] Loading generated C..."

  let source = readFile(C_PATH)
  sdfContext = loadSDF(source, RUNTIME_DIR)

  try:

    echo "[2/5] Loading Godot parameters..."

    loadParameters(sdfContext, JSON_PATH)

    sdfBounds = loadBounds(JSON_PATH)

    echo "Bounds enabled: ", sdfBounds.enabled
    echo "Bounds size: ", sdfBounds.size
    echo "Primitives: ", sdfContext.data.len div 4
    echo "Groups: ", sdfContext.grpTransforms.len div 16
    echo "Modifiers: ", sdfContext.modTransforms.len div 16

    # DUAL CONTOURING SETTINGS

    let worldBounds = calculateWorldBounds(sdfBounds)

    let (settings, elasticSettings) = loadSettings(JSON_PATH, worldBounds)

    # DUAL CONTOURING

    echo "\n[3/5] Generating Dual Contouring mesh..."

    var generatedMesh = buildDualContour(
      sceneSdf,
      settings
    )

    echo "Vertices: ", generatedMesh.vertexCount
    echo "Triangles: ", generatedMesh.triangleCount

    # ELASTIC RELAXATION

    echo "\n[4/5] Running Elastic Relaxation..."

    relaxMesh(
      generatedMesh,
      sceneSdf,
      elasticSettings
    )

    # EXPORT

    echo "\n[5/5] Exporting OBJ..."

    exportOBJ(
      generatedMesh,
      OUT_OBJ_PATH
    )

    echo "\n======================================"
    echo "          EXPORT COMPLETE"
    echo "======================================"

    echo "Output: exported.obj"

  finally:
    destroy(sdfContext)
    sdfContext = nil