extends RefCounted

# All dimensions are logical canvas pixels. A strip and two circular end caps
# cover exactly the same rounded segment used by the collision geometry.
var vertices:=PackedVector2Array()
var uv:=PackedVector2Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()

func quad(a:Vector2,b:Vector2,c:Vector2,d:Vector2,tx:float,color:Color) -> void:
	var first:=vertices.size()
	vertices.append_array(PackedVector2Array([a,b,c,d]))
	uv.append_array(PackedVector2Array([Vector2(-tx,-2),Vector2(tx,-2),Vector2(tx,2),Vector2(-tx,2)]))
	colors.append_array(PackedColorArray([color,color,color,color]))
	indices.append_array(PackedInt32Array([first,first+1,first+2,first,first+2,first+3]))

func dot(p:Vector2,r:float,color:Color) -> void:
	var x:=Vector2(2*r,0)
	var y:=Vector2(0,2*r)
	quad(p-x-y,p+x-y,p+x+y,p-x+y,2,color)

func line(a:Vector2,b:Vector2,r:float,color:Color) -> void:
	var side:Vector2=(b-a).normalized().orthogonal()*2*r
	quad(a-side,b-side,b+side,a+side,0,color)
	dot(a,r,color)
	dot(b,r,color)

func mesh() -> ArrayMesh:
	var result:=ArrayMesh.new()
	if vertices.is_empty():return result
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result
