class_name Interpolate
extends RefCounted

var w := -1
var h := -1
var a: Texture2DRD
var b: Texture2DRD
var a_unif: RDUniform
var b_unif: RDUniform
var a_blend: float
var b_blend: float

var rd: RenderingDevice
var shader: RID
var pipeline: RID


static func interpolate
(new_a: Texture2DRD, a_parts: float, new_b: Texture2DRD, b_parts: float) \
-> void:
	var a_size := new_a.get_size()
	var b_size := new_b.get_size()

	var i := Interpolate.new()
	i.w = int(min(a_size[0], b_size[0]))
	i.h = int(min(a_size[1], b_size[1]))
	i.a_blend = a_parts / (a_parts + b_parts)
	i.b_blend = 1.0 - i.a_blend
	i.a = new_a
	i.b = new_b
	i.run()


func _init () -> void:
	RenderingServer.call_on_render_thread(init_func)

func init_func () -> void:
	rd = RenderingServer.get_rendering_device()
	var rdss := RDShaderSource.new()
	var path := "res://interpolate.glsl"
	rdss.source_compute = FileAccess.open(path, FileAccess.READ).get_as_text()
	var shader_spirv := rd.shader_compile_spirv_from_source(rdss)
	Calculation.handle_any_errors(rdss.source_compute, shader_spirv)
	shader = rd.shader_create_from_spirv(shader_spirv)
	pipeline = rd.compute_pipeline_create(shader)


func run () -> void:
	RenderingServer.call_on_render_thread(run_func)

func run_func () -> void:
	a_unif = make_image_uniform(a)
	b_unif = make_image_uniform(b)
	a_unif.binding = 1
	b_unif.binding = 2

	var uniforms := \
		[make_struct_uniform(),
		 a_unif,
		 b_unif]
	var uniform_set := rd.uniform_set_create(uniforms, shader, 0)

	# group sizes incl. round-up division
	@warning_ignore("integer_division")
	var x_groups := (w + 16-1) / 16
	@warning_ignore("integer_division")
	var y_groups := (h + 16-1) / 16

	var compute_list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(compute_list, pipeline)
	rd.compute_list_bind_uniform_set(compute_list, uniform_set, 0)
	rd.compute_list_dispatch(compute_list, x_groups, y_groups, 1)
	rd.compute_list_end()

	rd.free_rid(uniforms[0].get_ids()[0])
	#rd.free_rid(uniforms[1].get_ids()[0])
	#rd.free_rid(uniforms[2].get_ids()[0])
	uniform_set = RID()


func make_struct_uniform () -> RDUniform:
	var bytes := bytes_for_uniform_struct()
	var buffer := rd.storage_buffer_create(bytes.size(), bytes)
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	uniform.binding = 0
	uniform.add_id(buffer)
	return uniform


func make_image_uniform (image: Texture2DRD) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.add_id(image.texture_rd_rid)
	return uniform


func bytes_for_uniform_struct () -> PackedByteArray:
	var WH := Vector2i(a.get_size())
	for vec_i in range(2):
		if WH[vec_i] > b.get_size()[vec_i]:
			WH[vec_i] = int(b.get_size()[vec_i])

	var bytes := PackedInt32Array([WH[0], WH[1]]).to_byte_array()
	bytes += PackedFloat32Array([a_blend, b_blend]).to_byte_array()
	return bytes
