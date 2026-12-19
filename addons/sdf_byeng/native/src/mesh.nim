
import math3d

type
  Mesh* = object
    positions*: seq[Vec3]
    normals*: seq[Vec3]
    indices*: seq[uint32]

proc initMesh*(): Mesh =
  result.positions = @[]
  result.normals = @[]
  result.indices = @[]

proc addVertex*(
  mesh: var Mesh,
  position, normal: Vec3
): uint32 =
  result = uint32(mesh.positions.len)

  mesh.positions.add(position)
  mesh.normals.add(normal)

proc addTriangle*(
  mesh: var Mesh,
  a, b, c: uint32
) =
  if a == b or b == c or c == a:
    return

  mesh.indices.add(a)
  mesh.indices.add(b)
  mesh.indices.add(c)

proc vertexCount*(mesh: Mesh): int =
  mesh.positions.len

proc triangleCount*(mesh: Mesh): int =
  mesh.indices.len div 3
