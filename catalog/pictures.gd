extends Node

# Pictures of the catalogue: official art from HoYoWiki, or the banner of a set. The server
# scales them down itself, so one for a tile takes about 40 KB. They are asked for when
# their tile comes into view, and kept on the disk. A look is a row of people.gd.
const Banners = preload("res://catalog/banners.gd")
const People = preload("res://catalog/people.gd")
const HEADERS := ["User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) ModelViewer/1.0"]
const LINES := 4
const ATTEMPTS := 5
var store
var ready_ones := {}          # name of a file -> texture
var tried := {}
var asked := {}               # name of a file -> the frame it was last looked at
var queue := []
var free_lines: Array[HTTPRequest] = []

func setup(source):
	store = source
	for i in LINES:
		var line := HTTPRequest.new()
		add_child(line)
		line.use_threads = true
		line.timeout = 16.
		line.body_size_limit = 4194304
		line.max_redirects = 0
		free_lines.append(line)

static func has_art(look: Array) -> bool:
	return look[2]!=""

static func has(look: Array) -> bool:
	return has_art(look) or Banners.URL.has(look[0])

static func address(look: Array, large: bool) -> String:
	if not has_art(look): return Banners.URL[look[0]]+("@100q.webp" if large else "@640w.webp")
	var from: String = look[2] if look[2].begins_with("https:") else People.BASE+look[2]
	return from+"?x-oss-process=image/resize,h_%d/format,webp"%(1500 if large else 720)

static func file_name(look: Array, large: bool) -> String:
	return ("art-large-" if large else "art-")+(look[0] if not has_art(look) else look[2].get_file().left(16))+".webp"

# The texture, or null while it is on its way.
func fetch(look: Array, large := false) -> Texture2D:
	var key := file_name(look,large)
	asked[key] = Engine.get_process_frames()
	if ready_ones.has(key): return ready_ones[key]
	if tried.has(key) or not has(look): return null
	tried[key] = 1
	if large: queue.push_front([look,large])
	else: queue.append([look,large])
	next()
	return null

func next():
	while not queue.is_empty() and not free_lines.is_empty():
		# First what is in view now, the rest was only scrolled past.
		var now := Engine.get_process_frames()
		var first := 0
		for i in queue.size():
			if now-asked[file_name(queue[i][0],queue[i][1])]<3:
				first = i
				break
		var job: Array = queue.pop_at(first)
		var line: HTTPRequest = free_lines.pop_back()
		var path: String = store.folder+"/"+file_name(job[0],job[1])
		if FileAccess.file_exists(path):
			WorkerThreadPool.add_task(load_file.bind(path,job,line))
			continue
		line.request_completed.connect(received.bind(job,line),CONNECT_ONE_SHOT)
		if line.request(address(job[0],job[1]),HEADERS if has_art(job[0]) else store.HEADERS)!=OK:
			for link in line.request_completed.get_connections(): line.request_completed.disconnect(link.callable)
			free_lines.append(line)
			return

func load_file(path: String, job: Array, line: HTTPRequest):
	decode(FileAccess.get_file_as_bytes(path),"",job,line)

func received(result: int, code: int, _headers, data: PackedByteArray, job: Array, line: HTTPRequest):
	if result==HTTPRequest.RESULT_SUCCESS and code==200:
		WorkerThreadPool.add_task(decode.bind(data,store.folder+"/"+file_name(job[0],job[1]),job,line))
	else:
		# A connection breaks off now and then, so it is worth asking again.
		var key := file_name(job[0],job[1])
		tried[key] += 1
		if code!=404 and tried[key]<=ATTEMPTS:
			get_tree().create_timer(.4*tried[key]).timeout.connect(func():
				queue.append(job)
				next())
		finish.call_deferred(null,job,line)

# Runs beside the main thread, so scrolling does not stumble.
func decode(data: PackedByteArray, save_to: String, job: Array, line: HTTPRequest):
	var img := Image.new()
	if img.load_webp_from_buffer(data)!=OK: img = null
	else:
		img.generate_mipmaps()
		if not save_to.is_empty():
			var file := FileAccess.open(save_to,FileAccess.WRITE)
			if file: file.store_buffer(data)
	finish.call_deferred(img,job,line)

func finish(img: Image, job: Array, line: HTTPRequest):
	free_lines.append(line)
	if img:
		ready_ones[file_name(job[0],job[1])] = ImageTexture.create_from_image(img)
	next()
