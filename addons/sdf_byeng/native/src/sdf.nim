import std/math
import math3d

# Sphere
proc sphere*(p, center: Vec3, radius: float32): float32 =
  length(p - center) - radius

# Box
proc box*(p, center, bounds: Vec3): float32 =
  let q = absVec(p - center) - bounds

  length(maxVec(q, 0'f32)) +
    min(maxComponent(q), 0'f32)

# Rounded Box
proc roundedBox*(
  p, center, bounds: Vec3,
  radius: float32
): float32 =
  let q = absVec(p - center) - bounds

  length(maxVec(q, 0'f32)) +
    min(maxComponent(q), 0'f32) - radius

# Union
proc union*(a, b: float32): float32 {.inline.} =
  min(a, b)

# Subtraction
proc subtraction*(a, b: float32): float32 {.inline.} =
  max(a, -b)

# Intersection
proc intersection*(a, b: float32): float32 {.inline.} =
  max(a, b)

# Complement
proc complement*(a: float32): float32 {.inline.} =
  -a

# Smooth Union
proc smoothUnion*(
  a, b, k: float32
): float32 =
  if k <= 0:
    return min(a, b)

  let h = max(k - abs(a-b), 0'f32) / k

  min(a,b) - k*h*h*0.25'f32

# Smooth Subtraction
proc smoothSubtraction*(
  a, b, k: float32
): float32 =
  -smoothUnion(-a, b, k)

# Smooth Intersection
proc smoothIntersection*(
  a, b, k: float32
): float32 =
  -smoothUnion(-a, -b, k)
