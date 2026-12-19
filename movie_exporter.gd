class_name Movie_Exporter
extends Process_With_N_Steps

var slice: Slice
var output: String
var output_result: Texture2DRD
var image_i := 0
var interp_i := 0


static func create (new_slice: Slice, new_output: String) -> Movie_Exporter:
	var exporter: Movie_Exporter
	if new_slice.render.perspective == Render_Info.PERSPECTIVE.BIRD:
		exporter = Bird_Movie_Exporter.new()
	if new_slice.render.perspective == Render_Info.PERSPECTIVE.PORTRAIT:
		exporter = Portrait_Movie_Exporter.new()
	exporter.output = new_output
	exporter.slice = new_slice.copy()
	exporter.modify_slice_to_start()
	exporter.init()
	exporter.write_info()
	return exporter

func write_image () -> void:
	var img := Image.new()
	img.copy_from(output_result.get_image())
	img.convert(Image.FORMAT_RGBA8)
	var fn := output + "/%05d.png" % image_i
	img.save_png(fn)

func write_info () -> void:
	var fps := str(slice.render.movie.fps)
	var fps_fn := output + "/00000_fps.txt"
	var fps_file = FileAccess.open(fps_fn, FileAccess.WRITE)
	fps_file.store_string(fps)

func modify_slice_to_start () -> void:
	var info := slice.render.movie
	var time_translation := info.start * slice.base.column(3)
	slice.position.translate_inplace(time_translation)
	if info.cc_enabled:
		slice.begin_cc()

func after_subimage_completed (result: Texture2DRD) -> void:
	if interp_i == 0:
		output_result = copy_texture(result)
	else:
		Interpolate.interpolate(output_result, interp_i, result, 1)

	interp_i += 1
	if interp_i == slice.render.movie.interpolate:
		after_image_completed()
		RenderingServer.get_rendering_device().free_rid(output_result.texture_rd_rid)
	else:
		slice.modify_for_1_step()


func after_image_completed () -> void:
	slice.modify_for_1_step()
	write_image()
	image_i += 1
	interp_i = 0
	if image_i == slice.render.movie.images:
		after_movie_completed()

func after_movie_completed () -> void:
	save_end_album()

func save_end_album () -> void:
	const ALBUM_SIZE := 256
	var fn := output + '/00000_end_album' + Album.FN_EXT
	var info := slice.render.movie
	var w_h := float(info.w) / float(info.h)
	var ew: int
	var eh: int
	if w_h > 1.0:
		ew = int(w_h * ALBUM_SIZE)
		eh = ALBUM_SIZE
	else:
		ew = ALBUM_SIZE
		eh = int(ALBUM_SIZE / w_h)

	var album := Album.new(1, 1, ew, eh)
	album.set_item(0, 0, slice)
	album.render(0, 0)
	album.save_as_files(fn)

func copy_texture (texture: Texture2DRD) -> Texture2DRD:
	var tf := RDTextureFormat.new()
	tf.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	tf.texture_type = RenderingDevice.TEXTURE_TYPE_2D
	tf.width = texture.get_width()
	tf.height = texture.get_height()
	tf.depth = 1
	tf.array_layers = 1
	tf.mipmaps = 1
	tf.usage_bits = \
		(RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT |
		 RenderingDevice.TEXTURE_USAGE_STORAGE_BIT |
		 RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT |
		 RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT)

	var copy := Texture2DRD.new()
	var rd := RenderingServer.get_rendering_device()
	copy.texture_rd_rid = rd.texture_create \
		(tf, RDTextureView.new(), [])

	Interpolate.interpolate(copy, 0, texture, 1)
	return copy


class Bird_Movie_Exporter \
extends Movie_Exporter:

	func _init () -> void:
		pass

	func init () -> void:
		n_steps = slice.render.movie.images

	func step_impl () -> void:
		var poster := Poster.new(slice, slice.render.movie)
		for _i in range(poster.n_steps()):
			poster.step()

		output_result = poster.paint.result
		after_image_completed()


class Portrait_Movie_Exporter \
extends Movie_Exporter:

	var paint := Portrait_Paint.new(Calculation.new())

	func _init () -> void:
		pass

	func init () -> void:
		var images := slice.render.movie.images
		var interp := slice.render.movie.interpolate
		var layers := slice.render.movie.layers
		n_steps = images * interp * layers
		paint.i = layers  # provoke start_portrait()

	func step_impl () -> void:
		var layers := slice.render.movie.layers
		if paint.i == layers:
			start_portrait()
		paint.step()
		if paint.i == layers:
			after_subimage_completed(paint.result)

	func start_portrait () -> void:
		var info := slice.render.movie
		var distance_noise := float(interp_i) / float(info.interpolate)
		var portrait := Portrait.new(slice, info.layers, distance_noise)
		paint.start(portrait, info)
