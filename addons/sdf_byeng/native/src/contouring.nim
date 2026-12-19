import math
import math3d
import gradients
import hermite
import qef
import mesh

type
  DCSettings* = object
    resolution*: int
    minBounds*: Vec3
    maxBounds*: Vec3
    bisectionIterations*: int
    gradientEpsilon*: float32
    qefRegularization*: float64

proc nodeIndex(
  x, y, z, n: int
): int {.inline.} =
  (z * n + y) * n + x

proc cellIndex(
  x, y, z, n: int
): int {.inline.} =
  (z * n + y) * n + x

proc cellPosition(
  settings: DCSettings,
  x, y, z: int
): Vec3 =
  let n = float32(settings.resolution)

  vec3(
    settings.minBounds.x +
      (settings.maxBounds.x-settings.minBounds.x) *
      float32(x)/n,

    settings.minBounds.y +
      (settings.maxBounds.y-settings.minBounds.y) *
      float32(y)/n,

    settings.minBounds.z +
      (settings.maxBounds.z-settings.minBounds.z) *
      float32(z)/n
  )

proc buildDualContour*(
  sdf: SdfFunction,
  settings: DCSettings
): Mesh =

  let n = settings.resolution

  if n < 2:
    raise newException(ValueError, "Resolution must be >= 2")

  let nodeCount = n+1

  # 1. Sample SDF grid

  var values = newSeq[float32](
    nodeCount * nodeCount * nodeCount
  )

  for z in 0..n:
    for y in 0..n:
      for x in 0..n:
        let p = cellPosition(settings,x,y,z)

        values[nodeIndex(x,y,z,nodeCount)] = sdf(p)

  # 2. Generate cell vertices

  var cellVertices = newSeq[int32](n*n*n)

  for i in 0..<cellVertices.len:
    cellVertices[i] = -1

  var mesh = initMesh()

  const cornerOffsets: array[8, array[3,int]] = [
    [0,0,0],
    [1,0,0],
    [0,1,0],
    [1,1,0],
    [0,0,1],
    [1,0,1],
    [0,1,1],
    [1,1,1]
  ]

  for z in 0..<n:
    for y in 0..<n:
      for x in 0..<n:

        var corners: array[8,Vec3]
        var cornerValues: array[8,float32]

        var hasInside = false
        var hasOutside = false

        for c in 0..7:
          let ox = cornerOffsets[c][0]
          let oy = cornerOffsets[c][1]
          let oz = cornerOffsets[c][2]

          corners[c] = cellPosition(
            settings,
            x+ox,
            y+oy,
            z+oz
          )

          cornerValues[c] = values[
            nodeIndex(
              x+ox,
              y+oy,
              z+oz,
              nodeCount
            )
          ]

          if cornerValues[c] < 0'f32:
            hasInside = true
          else:
            hasOutside = true

        # No surface crossing
        if not hasInside or not hasOutside:
          continue

        # 3. Hermite samples

        let samples = collectHermite(
          sdf,
          corners,
          cornerValues,
          settings.bisectionIterations
        )

        if samples.len == 0:
          continue

        # 4. QEF

        var q = initQEF()

        for sample in samples:
          q.addSample(sample)

        let lower = cellPosition(settings,x,y,z)
        let upper = cellPosition(settings,x+1,y+1,z+1)

        let solution = q.solveConstrained(
          lower,
          upper,
          settings.qefRegularization
        )

        if not solution.valid:
          continue

        let normal = sdfNormal(
          sdf,
          solution.position,
          settings.gradientEpsilon
        )

        let vertexId = mesh.addVertex(
          solution.position,
          normal
        )

        cellVertices[
          cellIndex(x,y,z,n)
        ] = int32(vertexId)

  # 5. Quad helper

  proc addQuad(
    a,b,c,d: int32,
    reverse: bool
  ) =
    if a < 0 or b < 0 or c < 0 or d < 0:
      return

    let ac = lengthSq(
      mesh.positions[int(a)] -
      mesh.positions[int(c)]
    )

    let bd = lengthSq(
      mesh.positions[int(b)] -
      mesh.positions[int(d)]
    )

    if ac <= bd:

      if not reverse:
        mesh.addTriangle(uint32(a),uint32(b),uint32(c))
        mesh.addTriangle(uint32(a),uint32(c),uint32(d))
      else:
        mesh.addTriangle(uint32(a),uint32(c),uint32(b))
        mesh.addTriangle(uint32(a),uint32(d),uint32(c))

    else:

      if not reverse:
        mesh.addTriangle(uint32(a),uint32(b),uint32(d))
        mesh.addTriangle(uint32(b),uint32(c),uint32(d))
      else:
        mesh.addTriangle(uint32(a),uint32(d),uint32(b))
        mesh.addTriangle(uint32(d),uint32(c),uint32(b))

  # 6. X-axis grid edges

  for z in 1..<n:
    for y in 1..<n:
      for x in 0..<n:

        let d0 = values[nodeIndex(x,y,z,nodeCount)]
        let d1 = values[nodeIndex(x+1,y,z,nodeCount)]

        if (d0 < 0'f32) == (d1 < 0'f32):
          continue

        let a = cellVertices[cellIndex(x,y-1,z-1,n)]
        let b = cellVertices[cellIndex(x,y,z-1,n)]
        let c = cellVertices[cellIndex(x,y,z,n)]
        let d = cellVertices[cellIndex(x,y-1,z,n)]

        addQuad(a,b,c,d,d0 >= 0'f32)

  # 7. Y-axis grid edges

  for z in 1..<n:
    for y in 0..<n:
      for x in 1..<n:

        let d0 = values[nodeIndex(x,y,z,nodeCount)]
        let d1 = values[nodeIndex(x,y+1,z,nodeCount)]

        if (d0 < 0'f32) == (d1 < 0'f32):
          continue

        let a = cellVertices[cellIndex(x-1,y,z-1,n)]
        let b = cellVertices[cellIndex(x-1,y,z,n)]
        let c = cellVertices[cellIndex(x,y,z,n)]
        let d = cellVertices[cellIndex(x,y,z-1,n)]

        addQuad(a,b,c,d,d0 >= 0'f32)

  # 8. Z-axis grid edges

  for z in 0..<n:
    for y in 1..<n:
      for x in 1..<n:

        let d0 = values[nodeIndex(x,y,z,nodeCount)]
        let d1 = values[nodeIndex(x,y,z+1,nodeCount)]

        if (d0 < 0'f32) == (d1 < 0'f32):
          continue

        let a = cellVertices[cellIndex(x-1,y-1,z,n)]
        let b = cellVertices[cellIndex(x,y-1,z,n)]
        let c = cellVertices[cellIndex(x,y,z,n)]
        let d = cellVertices[cellIndex(x-1,y,z,n)]

        addQuad(a,b,c,d,d0 >= 0'f32)

  result = mesh
