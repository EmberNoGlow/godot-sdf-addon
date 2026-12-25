import std/[json, math]
import math3d, gradients, hermite, mesh, contouring, octree
export octree

const
  cellProcFaceMask: array[12, array[3, int]] = [
    [0: 0, 4, 0], [0: 1, 5, 0], [0: 2, 6, 0], [0: 3, 7, 0],
    [0: 0, 2, 1], [0: 4, 6, 1], [0: 1, 3, 1], [0: 5, 7, 1],
    [0: 0, 1, 2], [0: 2, 3, 2], [0: 4, 5, 2], [0: 6, 7, 2]
  ]

  cellProcEdgeMask: array[6, array[5, int]] = [
    [0: 0, 1, 2, 3, 0], [0: 4, 5, 6, 7, 0],
    [0: 0, 4, 1, 5, 1], [0: 2, 6, 3, 7, 1],
    [0: 0, 2, 4, 6, 2], [0: 1, 3, 5, 7, 2]
  ]

  faceProcFaceMask: array[3, array[4, array[3, int]]] = [
    [0: [0: 4, 0, 0], [0: 5, 1, 0], [0: 6, 2, 0], [0: 7, 3, 0]],
    [0: [0: 2, 0, 1], [0: 6, 4, 1], [0: 3, 1, 1], [0: 7, 5, 1]],
    [0: [0: 1, 0, 2], [0: 3, 2, 2], [0: 5, 4, 2], [0: 7, 6, 2]]
  ]

  faceProcEdgeMask: array[3, array[4, array[6, int]]] = [
    [0: [0: 1, 4, 0, 5, 1, 1], [0: 1, 6, 2, 7, 3, 1], [0: 0, 4, 6, 0, 2, 2], [0: 0, 5, 7, 1, 3, 2]],
    [0: [0: 0, 2, 3, 0, 1, 0], [0: 0, 6, 7, 4, 5, 0], [0: 1, 2, 0, 6, 4, 2], [0: 1, 3, 1, 7, 5, 2]],
    [0: [0: 1, 1, 0, 3, 2, 0], [0: 1, 5, 4, 7, 6, 0], [0: 0, 1, 5, 0, 4, 1], [0: 0, 3, 7, 2, 6, 1]]
  ]

  edgeProcEdgeMask: array[3, array[2, array[5, int]]] = [
    [0: [0: 3, 2, 1, 0, 0], [0: 7, 6, 5, 4, 0]],
    [0: [0: 5, 1, 4, 0, 1], [0: 7, 3, 6, 2, 1]],
    [0: [0: 6, 4, 2, 0, 2], [0: 7, 5, 3, 1, 2]]
  ]

  processEdgeMask: array[3, array[4, int]] = [
    [0: 11, 10, 9, 8],
    [0: 7, 5, 6, 4],
    [0: 3, 2, 1, 0]
  ]

proc addQuad(m: var Mesh, a, b, c, d: int32, reverse: bool) =
  if a < 0 or b < 0 or c < 0 or d < 0:
    return

  var verts: array[4, int32]
  var count = 0
  let raw = [a, b, c, d]
  for v in raw:
    if count == 0 or verts[count - 1] != v:
      verts[count] = v
      inc count
  if count > 1 and verts[0] == verts[count - 1]:
    dec count

  if count < 3:
    return

  if count == 3:
    if not reverse:
      m.addTriangle(uint32(verts[0]), uint32(verts[1]), uint32(verts[2]))
    else:
      m.addTriangle(uint32(verts[0]), uint32(verts[2]), uint32(verts[1]))
    return

  let v0 = verts[0]
  let v1 = verts[1]
  let v2 = verts[2]
  let v3 = verts[3]

  let ac = lengthSq(m.positions[int(v0)] - m.positions[int(v2)])
  let bd = lengthSq(m.positions[int(v1)] - m.positions[int(v3)])

  if ac <= bd:
    if not reverse:
      m.addTriangle(uint32(v0), uint32(v1), uint32(v2))
      m.addTriangle(uint32(v0), uint32(v2), uint32(v3))
    else:
      m.addTriangle(uint32(v0), uint32(v2), uint32(v1))
      m.addTriangle(uint32(v0), uint32(v3), uint32(v2))
  else:
    if not reverse:
      m.addTriangle(uint32(v0), uint32(v1), uint32(v3))
      m.addTriangle(uint32(v1), uint32(v2), uint32(v3))
    else:
      m.addTriangle(uint32(v0), uint32(v3), uint32(v1))
      m.addTriangle(uint32(v1), uint32(v3), uint32(v2))

proc childNode(t: Octree, idx: uint32, c: int): uint32 {.inline.} =
  if t.nodes[int(idx)].isLeaf:
    return idx
  t.nodes[int(idx)].childBase + uint32(c)

proc edgeProc(t: Octree, m: var Mesh, n: array[4, uint32], dir: int) =
  if t.nodes[int(n[0])].isLeaf and
     t.nodes[int(n[1])].isLeaf and
     t.nodes[int(n[2])].isLeaf and
     t.nodes[int(n[3])].isLeaf:
    var maxDepth = -1
    var flip = false
    var signChange = false

    for i in 0..3:
      let node = t.nodes[int(n[i])]
      if not node.hasSurface:
        return
      let edge = processEdgeMask[dir][i]
      let c1 = cubeEdges[edge].a
      let c2 = cubeEdges[edge].b
      let m1 = int((node.signs shr c1) and 1'u8)
      let m2 = int((node.signs shr c2) and 1'u8)

      if int(node.depth) > maxDepth:
        maxDepth = int(node.depth)
        flip = m1 > 0
        signChange = m1 != m2

    if signChange:
      let v0 = t.nodes[int(n[0])].vertex
      let v1 = t.nodes[int(n[1])].vertex
      let v2 = t.nodes[int(n[2])].vertex
      let v3 = t.nodes[int(n[3])].vertex
      addQuad(m, v0, v1, v3, v2, not flip)
    return

  for i in 0..1:
    var cn: array[4, uint32]
    for j in 0..3:
      let c = edgeProcEdgeMask[dir][i][j]
      cn[j] = t.childNode(n[j], c)
    edgeProc(t, m, cn, edgeProcEdgeMask[dir][i][4])

proc faceProc(t: Octree, m: var Mesh, n: array[2, uint32], dir: int) =
  if t.nodes[int(n[0])].isLeaf and t.nodes[int(n[1])].isLeaf:
    return

  for i in 0..3:
    var cn: array[2, uint32]
    for j in 0..1:
      let c = faceProcFaceMask[dir][i][j]
      cn[j] = t.childNode(n[j], c)
    faceProc(t, m, cn, faceProcFaceMask[dir][i][2])

  let orders: array[2, array[4, int]] = [
    [0: 0, 0, 1, 1],
    [0: 0, 1, 0, 1]
  ]

  for i in 0..3:
    var cn: array[4, uint32]
    let ord = orders[faceProcEdgeMask[dir][i][0]]
    for j in 0..3:
      let c = faceProcEdgeMask[dir][i][j + 1]
      cn[j] = t.childNode(n[ord[j]], c)
    edgeProc(t, m, cn, faceProcEdgeMask[dir][i][5])

proc cellProc(t: Octree, m: var Mesh, idx: uint32) =
  if t.nodes[int(idx)].isLeaf:
    return

  let base = t.nodes[int(idx)].childBase
  for i in 0..7:
    cellProc(t, m, base + uint32(i))

  for i in 0..11:
    var cn: array[2, uint32]
    cn[0] = base + uint32(cellProcFaceMask[i][0])
    cn[1] = base + uint32(cellProcFaceMask[i][1])
    faceProc(t, m, cn, cellProcFaceMask[i][2])

  for i in 0..5:
    var cn: array[4, uint32]
    for j in 0..3:
      cn[j] = base + uint32(cellProcEdgeMask[i][j])
    edgeProc(t, m, cn, cellProcEdgeMask[i][4])

proc buildAdaptiveDualContour*(
  sdf: SdfFunction,
  settings: AdaptiveDCSettings
): Mesh =
  var t = initOctree(sdf, settings)
  t.buildOctree()

  var m = initMesh()
  for i in 0..<t.nodes.len:
    let n = t.nodes[i]
    if n.isLeaf and n.hasSurface:
      let s = t.sols[int(n.qef)]
      if s.valid:
        t.nodes[i].vertex = int32(m.addVertex(
          s.position,
          sdfNormal(sdf, s.position, settings.gradientEpsilon)))

  cellProc(t, m, 0)
  result = m

proc loadAdaptiveSettings*(
  path: string,
  dc: DCSettings
): tuple[enabled: bool, settings: AdaptiveDCSettings] =
  let root = parseFile(path)
  let cfg = root.getOrDefault("settings")

  var depth = 1
  while depth < 20 and (1 shl depth) < max(dc.resolution, 2):
    inc depth

  result.enabled = true
  result.settings = AdaptiveDCSettings(
    minBounds: dc.minBounds,
    maxBounds: dc.maxBounds,
    maxDepth: depth,
    errorThreshold: 0.05'f32,
    bisectionIterations: dc.bisectionIterations,
    gradientEpsilon: dc.gradientEpsilon,
    qefRegularization: dc.qefRegularization)

  if cfg != nil:
    result.enabled = cfg{"adaptive"}.getBool(true)
    result.settings.maxDepth = clamp(cfg{"max_depth"}.getInt(depth), 1, 20)
    result.settings.errorThreshold =
      cfg{"error_threshold"}.getFloat(0.05).float32
