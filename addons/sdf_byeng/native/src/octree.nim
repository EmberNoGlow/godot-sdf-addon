import math
import math3d
import gradients

type
  OctreeNode* = object
    center*: Vec3
    halfSize*: float32
    depth*: uint8

    children*: array[8, int32]
    childMask*: uint8

    isLeaf*: bool
    hasSurface*: bool

    error*: float32

  Octree* = object
    nodes*: seq[OctreeNode]
    maxDepth*: uint8
    tolerance*: float32

proc initOctree*(
  center: Vec3,
  halfSize: float32,
  maxDepth: uint8,
  tolerance: float32
): Octree =
  result.nodes = @[]
  result.maxDepth = maxDepth
  result.tolerance = tolerance

  var root = OctreeNode(
    center: center,
    halfSize: halfSize,
    depth: 0,
    isLeaf: true
  )

  for i in 0..7:
    root.children[i] = -1

  result.nodes.add(root)

proc childCenter(
  node: OctreeNode,
  index: int
): Vec3 =
  let h = node.halfSize * 0.5'f32

  vec3(
    node.center.x + (if (index and 1) != 0: h else: -h),
    node.center.y + (if (index and 2) != 0: h else: -h),
    node.center.z + (if (index and 4) != 0: h else: -h)
  )

proc splitNode*(
  tree: var Octree,
  nodeIndex: int
) =
  if nodeIndex < 0 or nodeIndex >= tree.nodes.len:
    return

  if not tree.nodes[nodeIndex].isLeaf:
    return

  if tree.nodes[nodeIndex].depth >= tree.maxDepth:
    return

  let parent = tree.nodes[nodeIndex]

  tree.nodes[nodeIndex].isLeaf = false

  for i in 0..7:
    var child = OctreeNode(
      center: childCenter(parent,i),
      halfSize: parent.halfSize*0.5'f32,
      depth: parent.depth+1,
      isLeaf: true
    )

    for j in 0..7:
      child.children[j] = -1

    let childIndex = int32(tree.nodes.len)

    tree.nodes.add(child)

    tree.nodes[nodeIndex].children[i] = childIndex
    tree.nodes[nodeIndex].childMask =
      tree.nodes[nodeIndex].childMask or (1'u8 shl i)

proc estimateCellError*(
  sdf: SdfFunction,
  node: OctreeNode
): float32 =
  let c = node.center
  let h = node.halfSize

  let d = sdf(c)

  # Estimate deviation from local tangent plane
  let g = gradient(sdf,c)

  let predicted =
    abs(d) / max(length(g),1e-8'f32)

  # Curvature-related variation
  let samples = [
    vec3(c.x+h,c.y,c.z),
    vec3(c.x-h,c.y,c.z),
    vec3(c.x,c.y+h,c.z),
    vec3(c.x,c.y-h,c.z),
    vec3(c.x,c.y,c.z+h),
    vec3(c.x,c.y,c.z-h)
  ]

  var variation = 0'f32

  for p in samples:
    variation = max(
      variation,
      abs(sdf(p)-(d+dot(g,p-c)))
    )

  max(predicted,variation)

proc refineNode*(
  tree: var Octree,
  sdf: SdfFunction,
  index: int
) =
  if index < 0 or index >= tree.nodes.len:
    return

  let node = tree.nodes[index]

  if node.depth >= tree.maxDepth:
    return

  let error = estimateCellError(sdf,node)

  tree.nodes[index].error = error

  let surfaceRange =
    node.halfSize * 1.75'f32

  if abs(sdf(node.center)) > surfaceRange + error:
    tree.nodes[index].hasSurface = false
    return

  tree.nodes[index].hasSurface = true

  if error > tree.tolerance:
    splitNode(tree,index)

    let children = tree.nodes[index].children

    for child in children:
      if child >= 0:
        refineNode(tree,sdf,int(child))
