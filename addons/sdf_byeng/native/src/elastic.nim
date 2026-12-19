import std/sets
import math3d
import gradients
import mesh

type
  ElasticSettings* = object
    iterations*: int
    relaxation*: float32
    gradientEpsilon*: float32
    projectionIterations*: int
    featureCos*: float32
    featureScale*: float32

proc edgeKey(a, b: uint32): uint64 {.inline.} =
  let lo = min(a,b)
  let hi = max(a,b)
  (uint64(lo) shl 32) or uint64(hi)

proc buildAdjacency(
  mesh: Mesh
): seq[seq[int]] =

  result = newSeq[seq[int]](mesh.positions.len)

  var seen = initHashSet[uint64]()

  for i in countup(0, mesh.indices.len-3, 3):
    let a = mesh.indices[i]
    let b = mesh.indices[i+1]
    let c = mesh.indices[i+2]

    let edges = [
      (a,b),
      (b,c),
      (c,a)
    ]

    for edge in edges:
      let u = edge[0]
      let v = edge[1]

      if u >= uint32(mesh.positions.len) or
         v >= uint32(mesh.positions.len):
        continue

      let key = edgeKey(u,v)

      if key in seen:
        continue

      seen.incl(key)

      result[int(u)].add(int(v))
      result[int(v)].add(int(u))

proc projectToSdf(
  sdf: SdfFunction,
  p: Vec3,
  iterations: int,
  eps: float32
): Vec3 =

  result = p

  for i in 0..<iterations:
    let d = sdf(result)
    let g = gradient(sdf,result,eps)
    let g2 = dot(g,g)

    if g2 < 1e-12'f32:
      break

    result = result - g * (d/g2)

proc relaxMesh*(
  mesh: var Mesh,
  sdf: SdfFunction,
  settings: ElasticSettings
) =

  if mesh.positions.len == 0:
    return

  if mesh.indices.len < 3:
    return

  let adjacency = buildAdjacency(mesh)

  var nextPositions = newSeq[Vec3](
    mesh.positions.len
  )

  for iteration in 0..<settings.iterations:

    # Calculate new positions without
    # modifying the current iteration.

    for i in 0..<mesh.positions.len:

      let current = mesh.positions[i]
      let neighbors = adjacency[i]

      if neighbors.len < 2:
        nextPositions[i] = current
        continue

      # Average neighbor position

      var average = vec3(0,0,0)

      for j in neighbors:
        average = average + mesh.positions[j]

      average = average * (1'f32 / float32(neighbors.len))

      # Tangential displacement

      let n = normalize(
        gradient(
          sdf,
          current,
          settings.gradientEpsilon
        )
      )

      if lengthSq(n) < 1e-12'f32:
        nextPositions[i] = current
        continue

      var displacement = average-current

      # Remove normal component.
      # Only move along the surface.

      displacement = displacement -
        n*dot(displacement,n)

      # Feature preservation

      var relaxation = settings.relaxation

      for j in neighbors:
        if j < mesh.normals.len:
          let neighborNormal = normalize(mesh.normals[j])

          if dot(n,neighborNormal) < settings.featureCos:
            relaxation *= settings.featureScale
            break

      var candidate =
        current + displacement*relaxation

      # Project back onto original SDF

      candidate = projectToSdf(
        sdf,
        candidate,
        settings.projectionIterations,
        settings.gradientEpsilon
      )

      nextPositions[i] = candidate

    # Jacobi update:
    # All vertices update simultaneously.

    for i in 0..<mesh.positions.len:
      mesh.positions[i] = nextPositions[i]

    # Recalculate normals

    for i in 0..<mesh.positions.len:
      mesh.normals[i] = normalize(
        gradient(
          sdf,
          mesh.positions[i],
          settings.gradientEpsilon
        )
      )
