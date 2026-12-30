extends Node

signal changed
signal finished(ok: bool, message: String)
signal measured(id: String)
const Source = preload("res://catalog/bilibili.gd")
const BASE := "https://www.bilibili.com/blackboard/"
const MAX_ARCHIVE := 384*1024*1024
const HEADERS := ["User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) ModelViewer/1.0","Referer: https://www.bilibili.com/"]
var folder := "user://ZZZ"
var packs := {}
var known := {}
var pages := {}
var pending := []
var succeeded := 0
var current := ""
var active := ""
var request := HTTPRequest.new()
var probe := HTTPRequest.new()
var sizes := {}
var asked := ""               # the set whose size is on its way
var temp := ""
var pattern := RegEx.new()

func _ready():
	pattern.compile(r"//(?:activity\.hdslb\.com/blackboard/|i0\.hdslb\.com/bfs/activity-plat/|jssz-boss\.hdslb\.com/activity_admin_upload/|activity-hdslb-com\.oss-cn-shanghai\.aliyuncs\.com/blackboard/)[\w一-龥./%+-]+\.zip")
	add_child(request)
	request.use_threads = true
	request.max_redirects = 0
	request.request_completed.connect(completed)
	add_child(probe)
	probe.timeout = 12.
	probe.max_redirects = 0
	probe.request_completed.connect(told)
	DirAccess.make_dir_recursive_absolute(folder)
	for row in Source.PACKS:
		var id := str(row[3])
		if not packs.has(id):
			packs[id] = {"title":row[1],"version":row[0],"url":row[2]}
		known[row[2]] = id
	for version in Source.PAGES:
		var file: String = folder+"/"+version+".txt"
		if FileAccess.file_exists(file):
			parse_page(version,FileAccess.get_file_as_string(file),false)

func parse_page(version: String, html: String, save: bool) -> bool:
	var links := PackedStringArray()
	for hit in pattern.search_all(html.replace("\\/","/")):
		var url := "https:"+hit.get_string()
		if url.contains("..") or url.length()>460 or url in links: continue
		links.append(url)
	if links.is_empty(): return false
	pages[version] = links
	for url in links:
		if known.has(url): continue
		var id := url.sha256_text().left(16)
		var name := url.get_file().get_basename().uri_decode().validate_filename().left(42)
		packs[id] = {"title":"ZZZ "+version+" · "+name,"version":version,"url":url}
		known[url] = id
	if save:
		var f := FileAccess.open(folder+"/"+version+".txt",FileAccess.WRITE)
		if f: f.store_string("\n".join(links))
	return true

func list_ids() -> Array:
	var ids := []
	for id in packs:
		var p: Dictionary = packs[id]
		if not id.is_valid_int() and pages.has(p.version) and not p.url in pages[p.version] and not FileAccess.file_exists(path(id)): continue
		ids.append(id)
	ids.sort_custom(func(a,b): return packs[a].title.naturalnocasecmp_to(packs[b].title)<0)
	return ids

func path(id: String) -> String:
	return folder+"/"+str(packs[id].title).validate_filename()+" - "+id+".zip"

# Bytes of a set: of the file, or as told by the source. Zero while nobody knows.
func size(id: String) -> int:
	if FileAccess.file_exists(path(id)):
		var f := FileAccess.open(path(id),FileAccess.READ)
		return f.get_length() if f else 0
	if active==id and request.get_body_size()>0: return request.get_body_size()
	return Source.SIZES.get(id,sizes.get(id,0))

static func megabytes(bytes: int) -> String:
	return "%d МБ"%maxi(1,roundi(bytes/1048576.))

# Sets that came with a newer page are not in the list yet: ask for the length alone.
func ask_size(id: String):
	if size(id)>0 or asked!="" or not packs.has(id): return
	asked = id
	if probe.request(address(id),HEADERS,HTTPClient.METHOD_HEAD)!=OK: asked = ""

func told(result: int, code: int, headers: PackedStringArray, _data: PackedByteArray):
	var id := asked
	asked = ""
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200: return
	for line in headers:
		if line.to_lower().begins_with("content-length:"): sizes[id] = line.get_slice(":",1).strip_edges().to_int()
	if sizes.get(id,0)>0: measured.emit(id)

func address(id: String) -> String:
	var url: String = packs[id].url
	return url.get_base_dir()+"/"+url.get_file().uri_decode().uri_encode().replace("%2B","+")

func busy() -> bool:
	return current!="" or active!=""

func refresh():
	if busy(): return
	pending = Source.PAGES.keys()
	succeeded = 0
	next_page()

func next_page():
	if pending.is_empty():
		current = ""
		var missing := Source.PAGES.size()-succeeded
		var msg := "Каталог оновлено" if not missing else "З кешу взято %d із %d сторінок"%[missing,Source.PAGES.size()]
		finished.emit(succeeded>0,msg)
		return
	current = pending.pop_back()
	changed.emit()
	request.download_file = ""
	request.body_size_limit = 4*1024*1024
	request.timeout = 12.
	if request.request(BASE+Source.PAGES[current]+".html",HEADERS)!=OK: next_page.call_deferred()

func download(id: String):
	if busy() or not packs.has(id): return
	if FileAccess.file_exists(path(id)):
		finished.emit(false,"Архів уже є в папці")
		return
	active = id
	temp = folder+"/."+id+"-"+str(OS.get_process_id())+".part"
	request.download_file = temp
	request.body_size_limit = MAX_ARCHIVE
	request.timeout = 180.
	changed.emit()
	if request.request(address(id),HEADERS)!=OK: stop("Не вдалося почати завантаження")

# Check the local header and the end of the central directory before publishing
# the file. Do not extract or execute any content from these third-party ZIPs.
static func valid_zip(file: String) -> bool:
	var f := FileAccess.open(file,FileAccess.READ)
	if not f or f.get_length()<52 or f.get_length()>MAX_ARCHIVE or f.get_32()!=0x04034b50: return false
	var start := maxi(0,f.get_length()-65557)
	f.seek(start)
	var tail := f.get_buffer(f.get_length()-start)
	for i in range(tail.size()-22,-1,-1):
		if tail[i]!=80 or tail.decode_u32(i)!=0x06054b50: continue
		if i+22+tail.decode_u16(i+20)!=tail.size() or tail.decode_u16(i+10)==0: continue
		var at := tail.decode_u32(i+16)
		if at+tail.decode_u32(i+12)!=start+i: continue
		f.seek(at)
		return f.get_32()==0x02014b50
	return false

func completed(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray):
	var ok := result==HTTPRequest.RESULT_SUCCESS and code==200
	if current!="":
		if ok and parse_page(current,data.get_string_from_utf8(),true): succeeded += 1
		next_page()
	elif active!="":
		if not ok:
			stop("Помилка HTTP %d"%code if code else "Немає з’єднання з Bilibili")
			return
		if not valid_zip(temp):
			stop("Отримано неповний або невірний ZIP")
			return
		var dest := path(active)
		if FileAccess.file_exists(dest) or DirAccess.rename_absolute(temp,dest)!=OK:
			stop("Не вдалося зберегти ZIP")
			return
		temp = ""
		active = ""
		finished.emit(true,"Збережено "+dest.get_file())

func stop(message := "Скасовано"):
	request.cancel_request()
	pending.clear()
	current = ""
	active = ""
	if temp!="" and FileAccess.file_exists(temp): DirAccess.remove_absolute(temp)
	temp = ""
	finished.emit(false,message)

func _exit_tree():
	if busy(): stop()
