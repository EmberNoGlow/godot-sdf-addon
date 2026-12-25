import std/[heapqueue, math]
import math3d, mesh

type
  Quadric = array[10, float64]

  EdgeCollapse = object
    u, v: int32
    cost: float64
    target: Vec3
    stamp: int32

proc `<`(a, b: EdgeCollapse): bool {.inline.} =
  a.cost < b.cost

proc planeQuadric(a, b, c, d: float64): Quadric {.inline.} =
  [
    a * a, a * b, a * c, a * d,
    b * b, b * c, b * d,
    c * c, c * d,
    d * d
  ]

proc addQuadric(q1: var Quadric, q2: Quadric) {.inline.} =
  for i in 0..9:
    q1[i] += q2[i]

proc evalQuadric(q: Quadric, p: Vec3): float64 {.inline.} =
  let x = float64(p.x)
  let y = float64(p.y)
  let z = float64(p.z)
  max(0.0,
    q[0] * x * x + 2.0 * q[1] * x * y + 2.0 * q[2] * x * z + 2.0 * q[3] * x +
    q[4] * y * y + 2.0 * q[5] * y * z + 2.0 * q[6] * y +
    q[7] * z * z + 2.0 * q[8] * z +
    q[9])

proc classifyFeature(
  tris: seq[int32],
  triRemoved: seq[bool],
  indices: seq[uint32],
  positions: seq[Vec3]
): int =
  var normals: seq[Vec3]
  for t in tris:
    if triRemoved[t]:
      continue
    let i0 = int(indices[t * 3 + 0])
    let i1 = int(indices[t * 3 + 1])
    let i2 = int(indices[t * 3 + 2])
    let cr = cross(positions[i1] - positions[i0], positions[i2] - positions[i0])
    let l = length(cr)
    if l <= 1e-12'f32:
      continue
    let n = cr / l
    var distinctNormal = true
    for existing in normals:
      if dot(existing, n) > 0.98'f32:
        distinctNormal = false
        break
    if distinctNormal:
      normals.add(n)

  if normals.len < 2:
    return 1

  for i in 0..<normals.len:
    for j in (i + 1)..<normals.len:
      let c = cross(normals[i], normals[j])
      let cl = length(c)
      if cl > 0.1'f32:
        let axis = c / cl
        for k in 0..<normals.len:
          if k == i or k == j:
            continue
          if abs(dot(axis, normals[k])) > 0.1'f32:
            return 3

  return 2

proc solveQuadric(
  q: Quadric,
  p0, p1: Vec3,
  featU, featV: int
): tuple[pos: Vec3, cost: float64] =
  if featU >= 3 and featV >= 3:
    return (p0, Inf)
  if featU >= 3:
    return (p0, evalQuadric(q, p0))
  if featV >= 3:
    return (p1, evalQuadric(q, p1))

  let c0 = evalQuadric(q, p0)
  let c1 = evalQuadric(q, p1)

  if featU > featV:
    return (p0, c0)
  if featV > featU:
    return (p1, c1)

  if c0 <= c1:
    return (p0, c0)
  else:
    return (p1, c1)

proc findRoot(remap: var seq[int32], x: int32): int32 {.inline.} =
  var r = x
  while remap[r] != r:
    remap[r] = remap[remap[r]]
    r = remap[r]
  r

proc pushEdge(
  heap: var HeapQueue[EdgeCollapse],
  remap: var seq[int32],
  vertRemoved: seq[bool],
  quadrics: seq[Quadric],
  positions: seq[Vec3],
  vertStamp: seq[int32],
  vertFeat: seq[int],
  maxError: float64,
  u0, v0: int32
) =
  let u = findRoot(remap, u0)
  let v = findRoot(remap, v0)
  if u == v or vertRemoved[u] or vertRemoved[v]:
    return
  if vertFeat[u] >= 3 and vertFeat[v] >= 3:
    return
  var q = quadrics[u]
  addQuadric(q, quadrics[v])
  let res = solveQuadric(q, positions[u], positions[v], vertFeat[u], vertFeat[v])
  if res.cost <= maxError:
    heap.push(EdgeCollapse(
      u: u,
      v: v,
      cost: res.cost,
      target: res.pos,
      stamp: vertStamp[u] + vertStamp[v]
    ))

proc checkLinkCondition(
  remap: var seq[int32],
  indices: seq[uint32],
  triRemoved: seq[bool],
  vertTris: seq[seq[int32]],
  u, v: int32
): bool =
  var neighborsU: seq[int32]
  for t in vertTris[u]:
    if triRemoved[t]:
      continue
    let a = findRoot(remap, int32(indices[t * 3 + 0]))
    let b = findRoot(remap, int32(indices[t * 3 + 1]))
    let c = findRoot(remap, int32(indices[t * 3 + 2]))
    for x in [a, b, c]:
      if x != u and x != v and x notin neighborsU:
        neighborsU.add(x)

  var sharedCount = 0
  var seenShared: seq[int32]
  for t in vertTris[v]:
    if triRemoved[t]:
      continue
    let a = findRoot(remap, int32(indices[t * 3 + 0]))
    let b = findRoot(remap, int32(indices[t * 3 + 1]))
    let c = findRoot(remap, int32(indices[t * 3 + 2]))
    for x in [a, b, c]:
      if x != u and x != v and x in neighborsU and x notin seenShared:
        seenShared.add(x)
        inc sharedCount

  sharedCount == 2

proc checkTrianglesValid(
  remap: var seq[int32],
  indices: seq[uint32],
  positions: seq[Vec3],
  triRemoved: seq[bool],
  tris: seq[int32],
  movingVert: int32,
  otherVert: int32,
  target: Vec3
): bool =
  for t in tris:
    if triRemoved[t]:
      continue
    let idx = [
      findRoot(remap, int32(indices[t * 3 + 0])),
      findRoot(remap, int32(indices[t * 3 + 1])),
      findRoot(remap, int32(indices[t * 3 + 2]))
    ]
    if idx[0] == otherVert or idx[1] == otherVert or idx[2] == otherVert:
      continue
    let oldCr = cross(
      positions[idx[1]] - positions[idx[0]],
      positions[idx[2]] - positions[idx[0]])
    let oldLen = length(oldCr)
    if oldLen <= 1e-12'f32:
      continue
    let oldN = oldCr / oldLen
    let p0 = if idx[0] == movingVert: target else: positions[idx[0]]
    let p1 = if idx[1] == movingVert: target else: positions[idx[1]]
    let p2 = if idx[2] == movingVert: target else: positions[idx[2]]
    let newCr = cross(p1 - p0, p2 - p0)
    let newLen = length(newCr)
    if newLen <= 1e-12'f32:
      return false
    let newN = newCr / newLen
    if dot(oldN, newN) < 0.995'f32:
      return false
  true

proc decimateMesh*(m: var Mesh, maxError: float64) =
  let vCount = m.positions.len
  let tCount = m.indices.len div 3
  if vCount < 4 or tCount < 2 or maxError <= 0.0:
    return

  var quadrics = newSeq[Quadric](vCount)
  var vertTris = newSeq[seq[int32]](vCount)
  var triRemoved = newSeq[bool](tCount)
  var vertRemoved = newSeq[bool](vCount)
  var vertStamp = newSeq[int32](vCount)
  var vertFeat = newSeq[int](vCount)
  var remap = newSeq[int32](vCount)
  for i in 0..<vCount:
    remap[i] = int32(i)

  for t in 0..<tCount:
    let i0 = int(m.indices[t * 3 + 0])
    let i1 = int(m.indices[t * 3 + 1])
    let i2 = int(m.indices[t * 3 + 2])
    let p0 = m.positions[i0]
    let p1 = m.positions[i1]
    let p2 = m.positions[i2]
    let cr = cross(p1 - p0, p2 - p0)
    let lenCr = length(cr)
    if lenCr <= 1e-12'f32:
      triRemoved[t] = true
      continue
    let n = cr / lenCr
    let a = float64(n.x)
    let b = float64(n.y)
    let c = float64(n.z)
    let d = -(a * float64(p0.x) + b * float64(p0.y) + c * float64(p0.z))
    let q = planeQuadric(a, b, c, d)
    addQuadric(quadrics[i0], q)
    addQuadric(quadrics[i1], q)
    addQuadric(quadrics[i2], q)
    vertTris[i0].add(int32(t))
    vertTris[i1].add(int32(t))
    vertTris[i2].add(int32(t))

  for v in 0..<vCount:
    vertFeat[v] = classifyFeature(vertTris[v], triRemoved, m.indices, m.positions)
    var boundaryCount = 0
    for t in vertTris[v]:
      if triRemoved[t]:
        continue
      let i0 = int(m.indices[t * 3 + 0])
      let i1 = int(m.indices[t * 3 + 1])
      let i2 = int(m.indices[t * 3 + 2])
      let edges = [[0: i0, i1], [0: i1, i2], [0: i2, i0]]
      for e in edges:
        if e[0] != v and e[1] != v:
          continue
        var shared = 0
        for t2 in vertTris[v]:
          if triRemoved[t2]:
            continue
          let j0 = int(m.indices[t2 * 3 + 0])
          let j1 = int(m.indices[t2 * 3 + 1])
          let j2 = int(m.indices[t2 * 3 + 2])
          if (j0 == e[0] or j1 == e[0] or j2 == e[0]) and
             (j0 == e[1] or j1 == e[1] or j2 == e[1]):
            inc shared
        if shared == 1:
          inc boundaryCount
    if boundaryCount > 0:
      vertFeat[v] = 3
      for k in 0..9:
        quadrics[v][k] *= 1000.0

  var heap = initHeapQueue[EdgeCollapse]()

  for t in 0..<tCount:
    if triRemoved[t]:
      continue
    let i0 = int32(m.indices[t * 3 + 0])
    let i1 = int32(m.indices[t * 3 + 1])
    let i2 = int32(m.indices[t * 3 + 2])
    if i0 < i1: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, i0, i1)
    if i1 < i2: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, i1, i2)
    if i2 < i0: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, i2, i0)

  while heap.len > 0:
    let item = heap.pop()
    let u = findRoot(remap, item.u)
    let v = findRoot(remap, item.v)
    if u == v or vertRemoved[u] or vertRemoved[v]:
      continue
    if vertStamp[u] + vertStamp[v] != item.stamp:
      continue
    if vertFeat[u] >= 3 and vertFeat[v] >= 3:
      continue

    if not checkLinkCondition(remap, m.indices, triRemoved, vertTris, u, v):
      continue

    if not checkTrianglesValid(remap, m.indices, m.positions, triRemoved, vertTris[u], u, v, item.target):
      continue
    if not checkTrianglesValid(remap, m.indices, m.positions, triRemoved, vertTris[v], v, u, item.target):
      continue

    m.positions[u] = item.target
    addQuadric(quadrics[u], quadrics[v])
    vertFeat[u] = max(vertFeat[u], vertFeat[v])
    vertRemoved[v] = true
    remap[v] = u
    inc vertStamp[u]

    for t in vertTris[v]:
      if triRemoved[t]:
        continue
      let a = findRoot(remap, int32(m.indices[t * 3 + 0]))
      let b = findRoot(remap, int32(m.indices[t * 3 + 1]))
      let c = findRoot(remap, int32(m.indices[t * 3 + 2]))
      if a == b or b == c or c == a:
        triRemoved[t] = true
      else:
        vertTris[u].add(t)

    var cleanedTris: seq[int32]
    for t in vertTris[u]:
      if not triRemoved[t]:
        let a = findRoot(remap, int32(m.indices[t * 3 + 0]))
        let b = findRoot(remap, int32(m.indices[t * 3 + 1]))
        let c = findRoot(remap, int32(m.indices[t * 3 + 2]))
        if a == b or b == c or c == a:
          triRemoved[t] = true
        else:
          cleanedTris.add(t)
          if a != u: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, u, a)
          if b != u: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, u, b)
          if c != u: pushEdge(heap, remap, vertRemoved, quadrics, m.positions, vertStamp, vertFeat, maxError, u, c)
    vertTris[u] = cleanedTris

  var newPositions: seq[Vec3]
  var newIndices: seq[uint32]
  var finalMap = newSeq[int32](vCount)
  for i in 0..<vCount:
    finalMap[i] = -1

  for t in 0..<tCount:
    if triRemoved[t]:
      continue
    let r0 = findRoot(remap, int32(m.indices[t * 3 + 0]))
    let r1 = findRoot(remap, int32(m.indices[t * 3 + 1]))
    let r2 = findRoot(remap, int32(m.indices[t * 3 + 2]))
    if r0 == r1 or r1 == r2 or r2 == r0:
      continue
    let raw = [0: r0, r1, r2]
    for k in 0..2:
      let r = raw[k]
      if finalMap[r] < 0:
        finalMap[r] = int32(newPositions.len)
        newPositions.add(m.positions[r])
      newIndices.add(uint32(finalMap[r]))

  var newNormals = newSeq[Vec3](newPositions.len)
  let finalTris = newIndices.len div 3
  for t in 0..<finalTris:
    let i0 = int(newIndices[t * 3 + 0])
    let i1 = int(newIndices[t * 3 + 1])
    let i2 = int(newIndices[t * 3 + 2])
    let cr = cross(
      newPositions[i1] - newPositions[i0],
      newPositions[i2] - newPositions[i0])
    newNormals[i0] = newNormals[i0] + cr
    newNormals[i1] = newNormals[i1] + cr
    newNormals[i2] = newNormals[i2] + cr

  for i in 0..<newNormals.len:
    let l = length(newNormals[i])
    if l > 1e-12'f32:
      newNormals[i] = newNormals[i] / l
    else:
      newNormals[i] = vec3(0'f32, 1'f32, 0'f32)

  m.positions = newPositions
  m.normals = newNormals
  m.indices = newIndices
