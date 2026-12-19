import math3d
import gradients

type
  HermiteSample* = object
    position*: Vec3
    normal*: Vec3

# Bisection root finding
proc findIntersection*(
  sdf: SdfFunction,
  a, b: Vec3,
  da, db: float32,
  iterations: int = 12
): Vec3 =

  var lo = a
  var hi = b
  var dlo = da

  for i in 0..<iterations:
    let mid = (lo + hi) * 0.5'f32
    let dm = sdf(mid)

    if (dlo < 0'f32) == (dm < 0'f32):
      lo = mid
      dlo = dm
    else:
      hi = mid

  (lo + hi) * 0.5'f32

# Generate Hermite sample
proc createHermiteSample*(
  sdf: SdfFunction,
  a, b: Vec3,
  da, db: float32,
  iterations: int = 12
): HermiteSample =

  let p = findIntersection(
    sdf, a, b, da, db, iterations
  )

  result.position = p
  result.normal = sdfNormal(sdf, p)

# 12 edges of a cube
const cubeEdges* : array[12, tuple[a,b: int]] = [
  (0,1), (2,3), (4,5), (6,7),
  (0,2), (1,3), (4,6), (5,7),
  (0,4), (1,5), (2,6), (3,7)
]

proc collectHermite*(
  sdf: SdfFunction,
  corners: array[8, Vec3],
  values: array[8, float32],
  iterations: int = 12
): seq[HermiteSample] =

  result = @[]

  for edge in cubeEdges:
    let a = edge.a
    let b = edge.b

    let da = values[a]
    let db = values[b]

    if (da < 0'f32) != (db < 0'f32):
      result.add(
        createHermiteSample(
          sdf,
          corners[a],
          corners[b],
          da,
          db,
          iterations
        )
      )
