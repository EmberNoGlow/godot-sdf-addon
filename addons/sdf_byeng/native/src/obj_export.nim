import std/strformat
import mesh

proc exportOBJ*(
  mesh: Mesh,
  filename: string
) =
  var file = open(filename, fmWrite)

  defer: file.close()

  file.write("# Nim Dual Contouring Engine\n")

  # Vertices
  for p in mesh.positions:
    file.write(
      &"v {p.x:.8f} {p.y:.8f} {p.z:.8f}\n"
    )

  # Normals
  for n in mesh.normals:
    file.write(
      &"vn {n.x:.8f} {n.y:.8f} {n.z:.8f}\n"
    )

  # Faces
  for i in countup(0, mesh.indices.len-3, 3):
    let a = mesh.indices[i]+1
    let b = mesh.indices[i+1]+1
    let c = mesh.indices[i+2]+1

    file.write(
      &"f {a}//{a} {b}//{b} {c}//{c}\n"
    )
