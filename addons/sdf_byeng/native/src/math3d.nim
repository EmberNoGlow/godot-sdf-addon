import std/math

type
  Vec2* = object
    x*, y*: float32

  Vec3* = object
    x*, y*, z*: float32

  Vec4* = object
    x*, y*, z*, w*: float32

# Constructors

proc vec2*(x, y: float32): Vec2 =
  Vec2(x: x, y: y)

proc vec3*(x, y, z: float32): Vec3 =
  Vec3(x: x, y: y, z: z)

proc vec4*(x, y, z, w: float32): Vec4 =
  Vec4(x: x, y: y, z: z, w: w)

# Vec3 arithmetic

proc `+`*(a, b: Vec3): Vec3 {.inline.} =
  vec3(a.x+b.x, a.y+b.y, a.z+b.z)

proc `-`*(a, b: Vec3): Vec3 {.inline.} =
  vec3(a.x-b.x, a.y-b.y, a.z-b.z)

proc `*`*(a: Vec3, s: float32): Vec3 {.inline.} =
  vec3(a.x*s, a.y*s, a.z*s)

proc `/`*(a: Vec3, s: float32): Vec3 {.inline.} =
  vec3(a.x/s, a.y/s, a.z/s)

# Vector operations

proc dot*(a, b: Vec3): float32 {.inline.} =
  a.x*b.x + a.y*b.y + a.z*b.z

proc cross*(a, b: Vec3): Vec3 {.inline.} =
  vec3(
    a.y*b.z - a.z*b.y,
    a.z*b.x - a.x*b.z,
    a.x*b.y - a.y*b.x
  )

proc lengthSq*(v: Vec3): float32 {.inline.} =
  dot(v, v)

proc length*(v: Vec3): float32 {.inline.} =
  sqrt(lengthSq(v))

proc normalize*(v: Vec3): Vec3 {.inline.} =
  let l = length(v)

  if l > 1e-8'f32:
    v / l
  else:
    vec3(0, 0, 0)

proc distance*(a, b: Vec3): float32 {.inline.} =
  length(a - b)

proc absVec*(v: Vec3): Vec3 {.inline.} =
  vec3(abs(v.x), abs(v.y), abs(v.z))

proc maxVec*(v: Vec3, s: float32): Vec3 {.inline.} =
  vec3(max(v.x,s), max(v.y,s), max(v.z,s))

proc minComponent*(v: Vec3): float32 =
  min(v.x, min(v.y, v.z))

proc maxComponent*(v: Vec3): float32 =
  max(v.x, max(v.y, v.z))

proc transformPoint*(
  m: array[16, cfloat],
  p: Vec3
): Vec3 =
  result = vec3(
    (m[0] * p.x + m[4] * p.y + m[8]  * p.z + m[12]).float32,
    (m[1] * p.x + m[5] * p.y + m[9]  * p.z + m[13]).float32,
    (m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]).float32
  )