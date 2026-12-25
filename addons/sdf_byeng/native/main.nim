import src/math3d
import src/mesh
import src/contouring
import src/adaptive_contouring
import src/obj_export
import src/decimate
import src/elastic

import src/runtime_c
import std/[json, os]

type
  SDFBounds* = object
    transform*: array[16, cfloat]
    size*: Vec3
    enabled*: bool

  PostProcessSettings* = object
    decimateEnabled*: bool
    decimateErrorFactor*: float64
    normalsCreaseAngle*: float32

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

proc loadParameters(ctx: SDFContext, root: JsonNode) =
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

proc loadBounds(root: JsonNode): SDFBounds =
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

proc loadSettings(
  root: JsonNode,
  worldBounds: tuple[minBounds: Vec3, maxBounds: Vec3]
): tuple[dc: DCSettings, elastic: ElasticSettings, post: PostProcessSettings] =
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
    result.post = PostProcessSettings(
      decimateEnabled: true,
      decimateErrorFactor: 0.01,
      normalsCreaseAngle: 45.0'f32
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

  result.post = PostProcessSettings(
    decimateEnabled: cfg{"decimate_enabled"}.getBool(true),
    decimateErrorFactor: cfg{"decimate_error_factor"}.getFloat(0.01),
    normalsCreaseAngle: cfg{"normals_crease_angle"}.getFloat(45.0).float32
  )

proc sceneSdf*(p: Vec3): float32 =
  let hit = sdfContext.evaluate([
    p.x.cfloat,
    p.y.cfloat,
    p.z.cfloat
  ])

  hit.dist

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

  let source = readFile(C_PATH)
  sdfContext = loadSDF(source, RUNTIME_DIR)

  try:
    let root = parseFile(JSON_PATH)

    loadParameters(sdfContext, root)

    sdfBounds = loadBounds(root)

    let worldBounds = calculateWorldBounds(sdfBounds)

    let (settings, elasticSettings, postSettings) = loadSettings(root, worldBounds)

    let (adaptiveEnabled, adaptiveSettings) =
      loadAdaptiveSettings(JSON_PATH, settings)

    echo "[SCENE]"
    echo "  Bounds enabled: ", sdfBounds.enabled
    echo "  Bounds size: ", sdfBounds.size
    echo "  World min: ", worldBounds.minBounds
    echo "  World max: ", worldBounds.maxBounds
    echo "  Primitives: ", sdfContext.data.len div 4
    echo "  Groups: ", sdfContext.grpTransforms.len div 16
    echo "  Modifiers: ", sdfContext.modTransforms.len div 16

    echo "[DUAL CONTOURING]"
    echo "  Resolution: ", settings.resolution
    echo "  Bisection iterations: ", settings.bisectionIterations
    echo "  Gradient epsilon: ", settings.gradientEpsilon
    echo "  QEF regularization: ", settings.qefRegularization

    echo "[ADAPTIVE TOPOLOGY]"
    echo "  Enabled: ", adaptiveEnabled
    echo "  Max depth: ", adaptiveSettings.maxDepth
    echo "  Error threshold: ", adaptiveSettings.errorThreshold

    echo "[ELASTIC RELAXATION]"
    echo "  Iterations: ", elasticSettings.iterations
    echo "  Relaxation: ", elasticSettings.relaxation
    echo "  Projection iterations: ", elasticSettings.projectionIterations
    echo "  Feature cos: ", elasticSettings.featureCos
    echo "  Feature scale: ", elasticSettings.featureScale

    echo "[DECIMATE]"
    echo "  Decimate enabled: ", postSettings.decimateEnabled
    echo "  Decimate error factor: ", postSettings.decimateErrorFactor
    echo "  Normals crease angle: ", postSettings.normalsCreaseAngle

    var generatedMesh =
      if adaptiveEnabled:
        buildAdaptiveDualContour(sceneSdf, adaptiveSettings)
      else:
        buildDualContour(sceneSdf, settings)

    echo "[MESH STATS]"
    echo "  Generated: ", generatedMesh.positions.len, " verts, ", generatedMesh.indices.len div 3, " tris"

    if elasticSettings.iterations > 0:
      relaxMesh(
        generatedMesh,
        sceneSdf,
        elasticSettings
      )
      echo "  After relax: ", generatedMesh.positions.len, " verts, ", generatedMesh.indices.len div 3, " tris"

    if postSettings.decimateEnabled:
      let voxelSize = length(worldBounds.maxBounds - worldBounds.minBounds) / float32(settings.resolution)
      let maxDecimateError = float64(voxelSize * voxelSize) * postSettings.decimateErrorFactor
      echo "  Voxel size: ", voxelSize, ", max decimate error: ", maxDecimateError
      decimateMesh(generatedMesh, maxDecimateError)
      echo "  After decimate: ", generatedMesh.positions.len, " verts, ", generatedMesh.indices.len div 3, " tris"

    computeMeshNormals(generatedMesh, postSettings.normalsCreaseAngle)
    echo "  After normals split: ", generatedMesh.positions.len, " verts, ", generatedMesh.indices.len div 3, " tris"

    exportOBJ(
      generatedMesh,
      OUT_OBJ_PATH
    )

    echo "======================================"
    echo "          EXPORT COMPLETE"
    echo "======================================"

  finally:
    destroy(sdfContext)
    sdfContext = nil
