import std/[tables, math]
import math3d, gradients, hermite, qef

type
  AdaptiveDCSettings* = object
    minBounds*: Vec3
    maxBounds*: Vec3
    maxDepth*: int
    errorThreshold*: float32
    bisectionIterations*: int
    gradientEpsilon*: float32
    qefRegularization*: float64

  OctNode* = object
    childBase*: uint32
    qef*: uint32
    vertex*: int32
    signs*: uint8
    depth*: uint8
    childMask*: uint8
    hasSurf*: bool

  Octree* = object
    nodes*: seq[OctNode]
    sols*: seq[QEFResult]
    qefs: seq[QEF]
    freeBlocks: seq[uint32]
    freeQefs: seq[uint32]
    cache: Table[uint64, float32]
    sdf*: SdfFunction
    minBounds*, maxBounds*: Vec3
    maxDepth*, gridN*: int
    errorThreshold*: float32
    bisectionIterations*: int
    qefRegularization*: float64

proc gridKey(x, y, z: int): uint64 {.inline.} =
  uint64(x) or (uint64(y) shl 21) or (uint64(z) shl 42)

proc isLeaf*(n: OctNode): bool {.inline.} = n.childBase == 0

proc hasSurface*(n: OctNode): bool {.inline.} =
  n.hasSurf

proc initOctree*(sdf: SdfFunction, s: AdaptiveDCSettings): Octree =
  if s.maxDepth < 1 or s.maxDepth > 20:
    raise newException(ValueError, "maxDepth must be in 1..20")
  if s.maxBounds.x <= s.minBounds.x or
     s.maxBounds.y <= s.minBounds.y or
     s.maxBounds.z <= s.minBounds.z:
    raise newException(ValueError, "Invalid bounds")

  result.sdf = sdf
  result.minBounds = s.minBounds
  result.maxBounds = s.maxBounds
  result.maxDepth = s.maxDepth
  result.gridN = 1 shl s.maxDepth
  result.errorThreshold = s.errorThreshold
  result.bisectionIterations = s.bisectionIterations
  result.qefRegularization = s.qefRegularization
  result.cache = initTable[uint64, float32](1 shl 16)
  result.nodes = @[OctNode(vertex: -1)]

proc gridPos(t: var Octree, x, y, z: int): Vec3 {.inline.} =
  let f = 1'f32 / float32(t.gridN)
  vec3(
    t.minBounds.x + (t.maxBounds.x - t.minBounds.x) * (float32(x) * f),
    t.minBounds.y + (t.maxBounds.y - t.minBounds.y) * (float32(y) * f),
    t.minBounds.z + (t.maxBounds.z - t.minBounds.z) * (float32(z) * f))

proc sample(t: var Octree, x, y, z: int): float32 =
  let k = gridKey(x, y, z)
  let v = t.cache.getOrDefault(k, float32(NaN))
  if v == v:
    return v
  result = t.sdf(t.gridPos(x, y, z))
  t.cache[k] = result

proc cornerValue*(t: var Octree, x, y, z: int): float32 {.inline.} =
  t.sample(x, y, z)

proc allocBlock(t: var Octree): uint32 =
  if t.freeBlocks.len > 0:
    return t.freeBlocks.pop()
  result = uint32(t.nodes.len)
  t.nodes.setLen(t.nodes.len + 8)

proc allocQef(t: var Octree, q: QEF, s: QEFResult): uint32 =
  if t.freeQefs.len > 0:
    result = t.freeQefs.pop()
    t.qefs[int(result)] = q
    t.sols[int(result)] = s
  else:
    result = uint32(t.qefs.len)
    t.qefs.add(q)
    t.sols.add(s)

proc cellMightIntersect(t: var Octree, depth, gx, gy, gz, span: int, signs: uint8): bool =
  if signs != 0'u8 and signs != 255'u8:
    return true
  if depth < min(4, t.maxDepth):
    return true
  let lo = t.gridPos(gx, gy, gz)
  let hi = t.gridPos(gx + span, gy + span, gz + span)
  let center = (lo + hi) * 0.5'f32
  let radius = length(hi - lo) * 0.5'f32
  abs(t.sdf(center)) <= radius * 1.5'f32

proc canCollapseChildren(t: Octree, base: uint32): bool =
  var grid: array[27, uint8]
  for i in 0..7:
    let ch = t.nodes[int(base) + i]
    if not ch.isLeaf:
      return false
    if ch.hasSurf and not t.sols[int(ch.qef)].valid:
      return false
    let ox = i and 1
    let oy = (i shr 1) and 1
    let oz = (i shr 2) and 1
    for c in 0..7:
      let x = ox + (c and 1)
      let y = oy + ((c shr 1) and 1)
      let z = oz + ((c shr 2) and 1)
      grid[x + y * 3 + z * 9] = (ch.signs shr c) and 1'u8

  const edgePairs: array[12, array[2, int]] = [
    [0: 0, 1], [0: 2, 3], [0: 4, 5], [0: 6, 7],
    [0: 0, 2], [0: 1, 3], [0: 4, 6], [0: 5, 7],
    [0: 0, 4], [0: 1, 5], [0: 2, 6], [0: 3, 7]
  ]
  for i in 0..11:
    let a = edgePairs[i][0]
    let b = edgePairs[i][1]
    let ax = (a and 1) * 2
    let ay = ((a shr 1) and 1) * 2
    let az = ((a shr 2) and 1) * 2
    let bx = (b and 1) * 2
    let by = ((b shr 1) and 1) * 2
    let bz = ((b shr 2) and 1) * 2
    let mx = (ax + bx) shr 1
    let my = (ay + by) shr 1
    let mz = (az + bz) shr 1
    let sa = grid[ax + ay * 3 + az * 9]
    let sb = grid[bx + by * 3 + bz * 9]
    let sm = grid[mx + my * 3 + mz * 9]
    if sa == sb and sm != sa:
      return false

  true

proc buildCell(t: var Octree, idx: uint32, depth, gx, gy, gz, span: int) =
  var corners: array[8, Vec3]
  var vals: array[8, float32]
  var signs = 0'u8

  for c in 0..7:
    let cx = gx + (c and 1) * span
    let cy = gy + ((c shr 1) and 1) * span
    let cz = gz + ((c shr 2) and 1) * span
    corners[c] = t.gridPos(cx, cy, cz)
    vals[c] = t.sample(cx, cy, cz)
    if vals[c] < 0'f32:
      signs = signs or (1'u8 shl c)

  t.nodes[int(idx)].vertex = -1
  t.nodes[int(idx)].signs = signs
  t.nodes[int(idx)].depth = uint8(depth)
  t.nodes[int(idx)].childBase = 0
  t.nodes[int(idx)].childMask = 0
  t.nodes[int(idx)].hasSurf = false

  if not t.cellMightIntersect(depth, gx, gy, gz, span, signs):
    return

  if depth >= t.maxDepth:
    if signs != 0'u8 and signs != 255'u8:
      var q = initQEF()
      for e in cubeEdges:
        if (vals[e.a] < 0'f32) != (vals[e.b] < 0'f32):
          q.addSample(createHermiteSample(
            t.sdf, corners[e.a], corners[e.b], vals[e.a], vals[e.b],
            t.bisectionIterations))
      let lo = t.gridPos(gx, gy, gz)
      let hi = t.gridPos(gx + span, gy + span, gz + span)
      let sol = q.solveConstrained(lo, hi, t.qefRegularization)
      if sol.valid:
        t.nodes[int(idx)].qef = t.allocQef(q, sol)
        t.nodes[int(idx)].hasSurf = true
    return

  let base = t.allocBlock()
  t.nodes[int(idx)].childBase = base
  t.nodes[int(idx)].childMask = 255'u8
  let hs = span div 2

  for i in 0..7:
    t.buildCell(base + uint32(i), depth + 1,
      gx + (i and 1) * hs, gy + ((i shr 1) and 1) * hs,
      gz + ((i shr 2) and 1) * hs, hs)

  var anyChildActive = false
  for i in 0..7:
    let ch = int(base) + i
    if not t.nodes[ch].isLeaf or t.nodes[ch].hasSurf:
      anyChildActive = true
      break

  if not anyChildActive:
    for i in 0..7:
      t.nodes[int(base) + i] = OctNode(vertex: -1)
    t.freeBlocks.add(base)
    t.nodes[int(idx)].childBase = 0
    t.nodes[int(idx)].childMask = 0
    return

  if t.errorThreshold <= 0'f32:
    return

  if not t.canCollapseChildren(base):
    return

  var merged = initQEF()
  var childSurfaceCount = 0
  for i in 0..7:
    let ch = int(base) + i
    if t.nodes[ch].hasSurf:
      inc childSurfaceCount
      merged.merge(t.qefs[int(t.nodes[ch].qef)])

  if childSurfaceCount > 0 and merged.sampleCount > 0:
    let lo = t.gridPos(gx, gy, gz)
    let hi = t.gridPos(gx + span, gy + span, gz + span)
    let msol = merged.solveConstrained(lo, hi, t.qefRegularization)
    let cellDiag = length(hi - lo)
    let meanSqErr = evaluate(merged, msol.position) / float64(merged.sampleCount)
    let geomError = sqrt(meanSqErr) / float64(cellDiag)
    let rankScale =
      if msol.rank <= 1: 4.0
      elif msol.rank == 2: 2.5
      else: 1.5
    if msol.valid and geomError <= float64(t.errorThreshold) * rankScale:
      for i in 0..7:
        let ch = int(base) + i
        if t.nodes[ch].hasSurf:
          t.freeQefs.add(t.nodes[ch].qef)
        t.nodes[ch] = OctNode(vertex: -1)
      t.freeBlocks.add(base)
      t.nodes[int(idx)].childBase = 0
      t.nodes[int(idx)].childMask = 0
      t.nodes[int(idx)].qef = t.allocQef(merged, msol)
      t.nodes[int(idx)].hasSurf = true

proc buildOctree*(t: var Octree) =
  t.buildCell(0, 0, 0, 0, 0, t.gridN)
