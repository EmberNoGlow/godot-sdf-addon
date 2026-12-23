import std/[os, math]

const
  LibTCC = "libtcc.so"
  TCC_OUTPUT_MEMORY = 1

type
  TCCState = object

  HitInfo* {.bycopy.} = object
    dist*: cfloat
    matA*: cint
    matB*: cint
    blend*: cfloat

  SdfMapProc = proc(
    p: ptr cfloat,
    invTransforms: ptr cfloat,
    data: ptr cfloat,
    smoothness: ptr cfloat,
    grpInvTransforms: ptr cfloat,
    grpTransforms: ptr cfloat,
    modData: ptr cfloat,
    modInvTransforms: ptr cfloat,
    modTransforms: ptr cfloat
  ): HitInfo {.cdecl.}

  RuntimeC* = ref object
    state: ptr TCCState
    relocated: bool

  SDFContext* = ref object
    runtime: RuntimeC
    mapFn: SdfMapProc

    invTransforms*: seq[cfloat]
    data*: seq[cfloat]
    smoothness*: seq[cfloat]

    grpInvTransforms*: seq[cfloat]
    grpTransforms*: seq[cfloat]

    modData*: seq[cfloat]
    modInvTransforms*: seq[cfloat]
    modTransforms*: seq[cfloat]

proc tccNew(): ptr TCCState
  {.cdecl, importc: "tcc_new", dynlib: LibTCC.}

proc tccSetLibPath(s: ptr TCCState, path: cstring)
  {.cdecl, importc: "tcc_set_lib_path", dynlib: LibTCC.}

proc tccAddIncludePath(s: ptr TCCState, path: cstring): cint
  {.cdecl, importc: "tcc_add_include_path", dynlib: LibTCC.}

proc tccSetOutputType(s: ptr TCCState, output: cint): cint
  {.cdecl, importc: "tcc_set_output_type", dynlib: LibTCC.}

proc tccCompileString(s: ptr TCCState, code: cstring): cint
  {.cdecl, importc: "tcc_compile_string", dynlib: LibTCC.}

proc tccRelocate(s: ptr TCCState): cint
  {.cdecl, importc: "tcc_relocate", dynlib: LibTCC.}

proc tccGetSymbol(s: ptr TCCState, name: cstring): pointer
  {.cdecl, importc: "tcc_get_symbol", dynlib: LibTCC.}

proc tccAddSymbol(s: ptr TCCState, name: cstring, val: pointer): cint
  {.cdecl, importc: "tcc_add_symbol", dynlib: LibTCC.}

proc tccDelete(s: ptr TCCState)
  {.cdecl, importc: "tcc_delete", dynlib: LibTCC.}

proc tccSetOptions(s: ptr TCCState, str: cstring): cint
  {.cdecl, importc: "tcc_set_options", dynlib: LibTCC.}

proc cMemset(dest: pointer, val: cint, size: csize_t): pointer {.cdecl.} =
  if dest != nil and size > 0:
    var p = cast[ptr UncheckedArray[uint8]](dest)
    let b = cast[uint8](val)
    for i in 0 ..< size:
      p[i] = b
  return dest

proc cMemcpy(dest, src: pointer, size: csize_t): pointer {.cdecl.} =
  if dest != nil and src != nil and size > 0:
    copyMem(dest, src, size)
  return dest

proc fastAtan(x: cfloat): cfloat {.inline.} =
  let x2 = x * x
  return x * (0.9999993329f + x2 * (-0.3332985605f + x2 * (0.1994653599f + x2 * (-0.1390853351f + x2 * (0.0964200441f + x2 * (-0.0559098861f + x2 * (0.0218612288f - x2 * 0.0040540580f)))))))

proc cAtan2f(y, x: cfloat): cfloat {.cdecl.} =
  const PI = 3.14159265358979323846f
  const PI_2 = 1.57079632679489661923f
  if x == 0.0f:
    if y > 0.0f: return PI_2
    if y < 0.0f: return -PI_2
    return 0.0f
  var a: cfloat
  if abs(x) >= abs(y):
    a = fastAtan(y / x)
    if x < 0.0f:
      a = if y >= 0.0f: a + PI else: a - PI
  else:
    a = fastAtan(x / y)
    a = (if y > 0.0f: PI_2 else: -PI_2) - a
  return a

proc cAcosf(x: cfloat): cfloat {.cdecl.} =
  let clamped = max(-1.0f, min(1.0f, x))
  return cAtan2f(math.sqrt(1.0f - clamped * clamped), clamped)

proc cSqrtf(x: cfloat): cfloat {.cdecl.} = math.sqrt(x)
proc cRoundf(x: cfloat): cfloat {.cdecl.} = math.round(x)
proc cCosf(x: cfloat): cfloat {.cdecl.} = math.cos(x)
proc cSinf(x: cfloat): cfloat {.cdecl.} = math.sin(x)
proc cFminf(a, b: cfloat): cfloat {.cdecl.} = min(a, b)
proc cFmaxf(a, b: cfloat): cfloat {.cdecl.} = max(a, b)
proc cFabsf(x: cfloat): cfloat {.cdecl.} = abs(x)
proc cFloorf(x: cfloat): cfloat {.cdecl.} = math.floor(x)
proc cCeilf(x: cfloat): cfloat {.cdecl.} = math.ceil(x)
proc cPowf(x, y: cfloat): cfloat {.cdecl.} = math.pow(x, y)
proc cLogf(x: cfloat): cfloat {.cdecl.} = math.ln(x)

proc bindMathSymbols(state: ptr TCCState) =
  template addFn(symName: string, fn: untyped) =
    if tccAddSymbol(state, symName.cstring, cast[pointer](fn)) < 0:
      raise newException(IOError, "Cannot bind symbol: " & symName)

  addFn("sqrtf", cSqrtf)
  addFn("roundf", cRoundf)
  addFn("cosf", cCosf)
  addFn("sinf", cSinf)
  addFn("acosf", cAcosf)
  addFn("atan2f", cAtan2f)
  addFn("logf", cLogf)
  addFn("fminf", cFminf)
  addFn("fmaxf", cFmaxf)
  addFn("fabsf", cFabsf)
  addFn("floorf", cFloorf)
  addFn("ceilf", cCeilf)
  addFn("powf", cPowf)

  addFn("memset", cMemset)
  addFn("memcpy", cMemcpy)

proc defaultRuntimeDir(): string =
  getAppDir().parentDir() / "runtime"

proc compileC*(source: string, runtimeDir = defaultRuntimeDir()): RuntimeC =
  let state = tccNew()

  if state == nil:
    raise newException(IOError, "TinyCC initialization failed")

  try:
    tccSetLibPath(state, runtimeDir.cstring)

    let incDir = runtimeDir / "include"
    if tccAddIncludePath(state, incDir.cstring) < 0:
      raise newException(IOError, "Cannot add include path: " & incDir)

    if tccSetOutputType(state, TCC_OUTPUT_MEMORY) < 0:
      raise newException(IOError, "Cannot set memory output")

    if tccSetOptions(state, "-nostdlib") < 0:
      raise newException(IOError, "Cannot set TCC options")

    bindMathSymbols(state)

    if tccCompileString(state, source.cstring) < 0:
      raise newException(IOError, "C compilation failed")

    if tccRelocate(state) < 0:
      raise newException(IOError, "TCC relocation failed")

    new(result)
    result.state = state
    result.relocated = true

  except:
    tccDelete(state)
    raise

proc getSymbol*(rt: RuntimeC, name: string): pointer =
  if rt == nil or rt.state == nil or not rt.relocated:
    raise newException(IOError, "Runtime C is not initialized")

  result = tccGetSymbol(rt.state, name.cstring)

  if result == nil:
    raise newException(IOError, "Symbol not found: " & name)

proc destroy*(rt: RuntimeC) =
  if rt != nil and rt.state != nil:
    tccDelete(rt.state)
    rt.state = nil
    rt.relocated = false

proc loadSDF*(source: string, runtimeDir = defaultRuntimeDir()): SDFContext =
  new(result)

  result.runtime = compileC(source, runtimeDir)
  result.mapFn = cast[SdfMapProc](
    getSymbol(result.runtime, "map")
  )

proc evaluate*(ctx: SDFContext, p: array[3, cfloat]): HitInfo =
  if ctx == nil or ctx.runtime == nil:
    raise newException(IOError, "SDF context is not initialized")

  if ctx.invTransforms.len mod 16 != 0:
    raise newException(IOError, "Invalid invTransforms")

  if ctx.data.len mod 4 != 0:
    raise newException(IOError, "Invalid data")

  if ctx.grpInvTransforms.len mod 16 != 0:
    raise newException(IOError, "Invalid group transforms")

  if ctx.modInvTransforms.len mod 16 != 0:
    raise newException(IOError, "Invalid modifier transforms")

  template safePtr(s: seq[cfloat]): ptr cfloat =
    if s.len > 0: unsafeAddr s[0] else: nil

  result = ctx.mapFn(
    unsafeAddr p[0],
    safePtr(ctx.invTransforms),
    safePtr(ctx.data),
    safePtr(ctx.smoothness),
    safePtr(ctx.grpInvTransforms),
    safePtr(ctx.grpTransforms),
    safePtr(ctx.modData),
    safePtr(ctx.modInvTransforms),
    safePtr(ctx.modTransforms)
  )

proc destroy*(ctx: SDFContext) =
  if ctx != nil:
    destroy(ctx.runtime)
    ctx.runtime = nil
    ctx.mapFn = nil
