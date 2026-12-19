import math3d

type
  SdfFunction* = proc(p: Vec3): float32

proc gradient*(
  sdf: SdfFunction,
  p: Vec3,
  eps: float32 = 0.0001'f32
): Vec3 =
  let dx = vec3(eps, 0, 0)
  let dy = vec3(0, eps, 0)
  let dz = vec3(0, 0, eps)

  let gx = (sdf(p + dx) - sdf(p - dx)) / (2'f32 * eps)
  let gy = (sdf(p + dy) - sdf(p - dy)) / (2'f32 * eps)
  let gz = (sdf(p + dz) - sdf(p - dz)) / (2'f32 * eps)

  vec3(gx, gy, gz)

proc sdfNormal*(
  sdf: SdfFunction,
  p: Vec3,
  eps: float32 = 0.001'f32
): Vec3 =
  let g = gradient(sdf, p, eps)
  let lenSq = lengthSq(g)

  if lenSq < 1e-12'f32:
    return vec3(0, 1, 0)

  result = normalize(g)