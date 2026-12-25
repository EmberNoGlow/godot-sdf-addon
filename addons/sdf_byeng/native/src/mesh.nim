import math3d
import std/math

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

proc computeMeshNormals*(m: var Mesh, creaseAngleDeg: float32 = 45.0'f32) =
  let tCount = m.indices.len div 3
  if tCount == 0 or m.positions.len == 0:
    return

  let cosThreshold = 0.70710678'f32

  var faceNormals = newSeq[Vec3](tCount)
  var cornerWeights = newSeq[array[3, float32]](tCount)
  var vertTris = newSeq[seq[int32]](m.positions.len)

  for t in 0..<tCount:
    let i0 = int(m.indices[t * 3 + 0])
    let i1 = int(m.indices[t * 3 + 1])
    let i2 = int(m.indices[t * 3 + 2])

    let p0 = m.positions[i0]
    let p1 = m.positions[i1]
    let p2 = m.positions[i2]

    let e10 = p1 - p0
    let e20 = p2 - p0
    let e21 = p2 - p1

    let cr = cross(e10, e20)
    let lenCr = length(cr)
    if lenCr > 1e-12'f32:
      faceNormals[t] = cr / lenCr
    else:
      faceNormals[t] = vec3(0'f32, 1'f32, 0'f32)

    let l10 = length(e10)
    let l20 = length(e20)
    let l21 = length(e21)

    let a0 = if l10 > 1e-12'f32 and l20 > 1e-12'f32:
      1.0'f32 - clamp(dot(e10 / l10, e20 / l20), -1.0'f32, 1.0'f32)
    else:
      0.0'f32

    let a1 = if l10 > 1e-12'f32 and l21 > 1e-12'f32:
      1.0'f32 - clamp(dot((p0 - p1) / l10, e21 / l21), -1.0'f32, 1.0'f32)
    else:
      0.0'f32

    let a2 = if l20 > 1e-12'f32 and l21 > 1e-12'f32:
      1.0'f32 - clamp(dot((p0 - p2) / l20, (p1 - p2) / l21), -1.0'f32, 1.0'f32)
    else:
      0.0'f32

    cornerWeights[t] = [a0, a1, a2]

    vertTris[i0].add(int32(t))
    vertTris[i1].add(int32(t))
    vertTris[i2].add(int32(t))

  var newPositions: seq[Vec3]
  var newNormals: seq[Vec3]
  var newIndices = newSeq[uint32](tCount * 3)

  var vertBuckets = newSeq[seq[tuple[normal: Vec3, newIdx: uint32]]](m.positions.len)

  for t in 0..<tCount:
    let baseN = faceNormals[t]
    for c in 0..2:
      let vIdx = int(m.indices[t * 3 + c])
      var sumN = vec3(0'f32, 0'f32, 0'f32)

      for adjT in vertTris[vIdx]:
        let adjN = faceNormals[adjT]
        if dot(baseN, adjN) >= cosThreshold:
          var w = 1.0'f32
          for ac in 0..2:
            if int(m.indices[adjT * 3 + ac]) == vIdx:
              w = cornerWeights[adjT][ac]
              break
          sumN = sumN + adjN * w

      let lenN = length(sumN)
      let finalN = if lenN > 1e-12'f32: sumN / lenN else: baseN

      var assignedIdx = high(uint32)
      for bucket in vertBuckets[vIdx]:
        if dot(bucket.normal, finalN) > 0.999'f32:
          assignedIdx = bucket.newIdx
          break

      if assignedIdx == high(uint32):
        assignedIdx = uint32(newPositions.len)
        newPositions.add(m.positions[vIdx])
        newNormals.add(finalN)
        vertBuckets[vIdx].add((finalN, assignedIdx))

      newIndices[t * 3 + c] = assignedIdx

  m.positions = newPositions
  m.normals = newNormals
  m.indices = newIndices
