import std/math
import math3d
import hermite

type
  Mat3 = object
    m: array[3, array[3, float64]]

  QEF* = object
    ata: Mat3
    atb: array[3, float64]
    btb: float64
    massSum: array[3, float64]
    sampleCount*: int

  QEFResult* = object
    position*: Vec3
    error*: float64
    rank*: int
    valid*: bool

proc zeroMat3(): Mat3 =
  result = Mat3()

proc identityMat3(): Mat3 =
  for i in 0..2:
    result.m[i][i] = 1.0

proc addOuterProduct(
  a: var Mat3,
  v: array[3, float64]
) =
  for i in 0..2:
    for j in 0..2:
      a.m[i][j] += v[i] * v[j]

proc multiply(
  a: Mat3,
  v: array[3, float64]
): array[3, float64] =
  for i in 0..2:
    for j in 0..2:
      result[i] += a.m[i][j] * v[j]

proc initQEF*(): QEF =
  result.ata = zeroMat3()
  result.atb = [0.0, 0.0, 0.0]
  result.btb = 0.0
  result.massSum = [0.0, 0.0, 0.0]
  result.sampleCount = 0

proc addSample*(
  qef: var QEF,
  sample: HermiteSample
) =
  let p = [
    float64(sample.position.x),
    float64(sample.position.y),
    float64(sample.position.z)
  ]

  let n = [
    float64(sample.normal.x),
    float64(sample.normal.y),
    float64(sample.normal.z)
  ]

  let d = n[0]*p[0] + n[1]*p[1] + n[2]*p[2]

  qef.ata.addOuterProduct(n)

  for i in 0..2:
    qef.atb[i] += n[i] * d
    qef.massSum[i] += p[i]

  qef.btb += d*d
  inc qef.sampleCount

proc merge*(qef: var QEF, other: QEF) =
  for i in 0..2:
    for j in 0..2:
      qef.ata.m[i][j] += other.ata.m[i][j]
    qef.atb[i] += other.atb[i]
    qef.massSum[i] += other.massSum[i]
  qef.btb += other.btb
  qef.sampleCount += other.sampleCount

proc jacobiEigen(
  input: Mat3,
  eigenvalues: var array[3, float64],
  eigenvectors: var Mat3
) =
  var a = input
  eigenvectors = identityMat3()

  for iteration in 0..<32:
    var p = 0
    var q = 1
    var largest = abs(a.m[0][1])

    if abs(a.m[0][2]) > largest:
      p = 0
      q = 2
      largest = abs(a.m[0][2])

    if abs(a.m[1][2]) > largest:
      p = 1
      q = 2
      largest = abs(a.m[1][2])

    if largest < 1e-14:
      break

    let app = a.m[p][p]
    let aqq = a.m[q][q]
    let apq = a.m[p][q]

    let tau = (aqq-app)/(2.0*apq)

    let t =
      if tau >= 0.0:
        1.0/(tau+sqrt(1.0+tau*tau))
      else:
        -1.0/(-tau+sqrt(1.0+tau*tau))

    let c = 1.0/sqrt(1.0+t*t)
    let s = t*c

    for k in 0..2:
      if k != p and k != q:
        let akp = a.m[k][p]
        let akq = a.m[k][q]

        a.m[k][p] = c*akp-s*akq
        a.m[p][k] = a.m[k][p]

        a.m[k][q] = s*akp+c*akq
        a.m[q][k] = a.m[k][q]

    a.m[p][p] = app-t*apq
    a.m[q][q] = aqq+t*apq

    a.m[p][q] = 0.0
    a.m[q][p] = 0.0

    for k in 0..2:
      let vkp = eigenvectors.m[k][p]
      let vkq = eigenvectors.m[k][q]

      eigenvectors.m[k][p] = c*vkp-s*vkq
      eigenvectors.m[k][q] = s*vkp+c*vkq

  for i in 0..2:
    eigenvalues[i] = a.m[i][i]

proc evaluate*(
  qef: QEF,
  position: Vec3
): float64 =
  let x = [
    float64(position.x),
    float64(position.y),
    float64(position.z)
  ]

  let ax = multiply(qef.ata, x)

  var value = 0.0

  for i in 0..2:
    value += x[i]*ax[i]
    value -= 2.0*x[i]*qef.atb[i]

  value += qef.btb

  max(0.0, value)

proc solve*(
  qef: QEF,
  regularization: float64 = 0.0,
  eigenThreshold: float64 = 1e-10
): QEFResult =

  if qef.sampleCount == 0:
    return QEFResult(valid: false)

  let mass = [
    qef.massSum[0] / float64(qef.sampleCount),
    qef.massSum[1] / float64(qef.sampleCount),
    qef.massSum[2] / float64(qef.sampleCount)
  ]

  var matrix = qef.ata

  for i in 0..2:
    matrix.m[i][i] += regularization

  var eigenvalues: array[3, float64]
  var eigenvectors: Mat3

  jacobiEigen(matrix, eigenvalues, eigenvectors)

  let am = multiply(qef.ata, mass)

  let residual = [
    qef.atb[0] - am[0],
    qef.atb[1] - am[1],
    qef.atb[2] - am[2]
  ]

  var maxEigen = 0.0

  for value in eigenvalues:
    maxEigen = max(maxEigen, abs(value))

  let threshold = maxEigen * eigenThreshold

  var solution = mass
  var rank = 0

  for i in 0..2:
    if eigenvalues[i] > threshold:
      inc rank

      var projection = 0.0

      for j in 0..2:
        projection += eigenvectors.m[j][i] * residual[j]

      let coefficient = projection / eigenvalues[i]

      for j in 0..2:
        solution[j] += eigenvectors.m[j][i] * coefficient

  result.position = vec3(
    float32(solution[0]),
    float32(solution[1]),
    float32(solution[2])
  )

  result.error = evaluate(qef, result.position)
  result.rank = rank
  result.valid = true

proc solveSmallSystem(
  a: var array[3, array[4, float64]],
  n: int,
  x: var array[3, float64]
): bool =

  if n == 0:
    return true

  # Gaussian elimination with partial pivoting.
  for col in 0..<n:

    var pivot = col
    var largest = abs(a[col][col])

    for row in col+1..<n:
      let value = abs(a[row][col])

      if value > largest:
        largest = value
        pivot = row

    if largest < 1e-14:
      return false

    if pivot != col:
      for j in 0..n:
        let temp = a[col][j]
        a[col][j] = a[pivot][j]
        a[pivot][j] = temp

    let divisor = a[col][col]

    for j in col..n:
      a[col][j] /= divisor

    for row in 0..<n:
      if row == col:
        continue

      let factor = a[row][col]

      for j in col..n:
        a[row][j] -= factor * a[col][j]

  for i in 0..<n:
    x[i] = a[i][n]

  result = true

proc solveConstrained*(
  qef: QEF,
  minBounds, maxBounds: Vec3,
  regularization: float64 = 1e-6
): QEFResult =

  if qef.sampleCount == 0:
    return QEFResult(valid: false)

  # 1. Mass point

  let mass = [
    qef.massSum[0] / float64(qef.sampleCount),
    qef.massSum[1] / float64(qef.sampleCount),
    qef.massSum[2] / float64(qef.sampleCount)
  ]

  let lower = [
    float64(minBounds.x),
    float64(minBounds.y),
    float64(minBounds.z)
  ]

  let upper = [
    float64(maxBounds.x),
    float64(maxBounds.y),
    float64(maxBounds.z)
  ]

  for i in 0..2:
    if lower[i] > upper[i]:
      return QEFResult(valid: false)

  # 2. Regularized QEF matrix

  let lambda = max(regularization, 1e-12)

  var h: array[3, array[3, float64]]
  var rhs: array[3, float64]

  for i in 0..2:
    rhs[i] = qef.atb[i] + lambda * mass[i]

    for j in 0..2:
      h[i][j] = qef.ata.m[i][j]

    h[i][i] += lambda

  # 3. Enumerate active constraints

  var bestError = Inf
  var bestPosition: array[3, float64]
  var found = false

  # Each coordinate:
  # 0 = free
  # 1 = lower bound
  # 2 = upper bound

  for mask in 0..<27:

    var states: array[3, int]

    for axis in 0..2:
      let divisor =
        if axis == 0: 1
        elif axis == 1: 3
        else: 9

      states[axis] = (mask div divisor) mod 3

    var candidate = mass

    var freeAxes: array[3, int]
    var freeCount = 0

    # Fix active coordinates.

    for axis in 0..2:

      case states[axis]:

      of 0:
        freeAxes[freeCount] = axis
        inc freeCount

      of 1:
        candidate[axis] = lower[axis]

      of 2:
        candidate[axis] = upper[axis]

      else:
        discard

    # 4. Solve free coordinates

    var system: array[3, array[4, float64]]

    for row in 0..<freeCount:

      let i = freeAxes[row]

      var value = rhs[i]

      for axis in 0..2:
        if states[axis] != 0:
          value -= h[i][axis] * candidate[axis]

      for col in 0..<freeCount:
        let j = freeAxes[col]
        system[row][col] = h[i][j]

      system[row][freeCount] = value

    var solution: array[3, float64]

    if not solveSmallSystem(
      system,
      freeCount,
      solution
    ):
      continue

    for i in 0..<freeCount:
      candidate[freeAxes[i]] = solution[i]

    # 5. Check feasibility

    var valid = true

    for axis in 0..2:
      if candidate[axis] < lower[axis] - 1e-9 or
         candidate[axis] > upper[axis] + 1e-9:
        valid = false
        break

    if not valid:
      continue

    # 6. Evaluate actual objective

    let position = vec3(
      float32(candidate[0]),
      float32(candidate[1]),
      float32(candidate[2])
    )

    var error = evaluate(qef, position)

    for axis in 0..2:
      let delta = candidate[axis] - mass[axis]
      error += lambda * delta * delta

    if error < bestError:
      bestError = error
      bestPosition = candidate
      found = true

  # 7. Return best solution

  if not found:
    return QEFResult(valid: false)

  result.position = vec3(
    float32(bestPosition[0]),
    float32(bestPosition[1]),
    float32(bestPosition[2])
  )

  result.error = evaluate(qef, result.position)

  for axis in 0..2:
    let delta = bestPosition[axis] - mass[axis]
    result.error += lambda * delta * delta

  result.rank = solve(qef).rank
  result.valid = true
