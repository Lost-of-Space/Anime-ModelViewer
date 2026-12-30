extends RefCounted

# ZIPReader requires UTF-8. Give legacy GBK entries numeric aliases in a
# scratch copy only. No path supplied by an archive is written to disk.
const MAX_FILE := 96*1024*1024
var gbk := FileAccess.get_file_as_bytes("res://catalog/gbk.bin")
var variants := []
var remaining := 768*1024*1024
var count := 0
var files := {}
const Rar = preload("res://catalog/rar.gd")
const PACKS := ["zip","rar"]
const TAKEN := ["pmx","zip","rar","png","bmp","jpg","jpeg","webp","tga"]

# Archives made on a Mac hold UTF-8 names without saying so. Chinese and Japanese take three bytes a letter there.
func is_utf(bytes: PackedByteArray) -> bool:
	var i := 0
	var found := false
	while i<bytes.size():
		if bytes[i]<128:
			i += 1
			continue
		if i+2>=bytes.size() or bytes[i]&0xf0!=0xe0 or bytes[i+1]&0xc0!=0x80 or bytes[i+2]&0xc0!=0x80: return false
		found = true
		i += 3
	return found

func decode_name(bytes: PackedByteArray, utf: bool) -> String:
	if utf or is_utf(bytes): return bytes.get_string_from_utf8()
	var text := ""
	var i := 0
	while i<bytes.size():
		var c := bytes[i]
		i += 1
		if c<128: text += String.chr(c)
		elif c>=129 and c<=254 and i<bytes.size() and bytes[i]>=64 and bytes[i]<=254:
			var pos := ((c-129)*191+bytes[i]-64)*2
			if pos+2>gbk.size(): return ""
			text += String.chr(gbk.decode_u16(pos))
			i += 1
		else: return ""
	return text

func aliases(data: PackedByteArray) -> Dictionary:
	var end := data.size()-22
	while end>=maxi(0,data.size()-65557):
		if data.decode_u32(end)==0x06054b50 and end+22+data.decode_u16(end+20)==data.size(): break
		end -= 1
	if end<maxi(0,data.size()-65557): return {}
	var at := data.decode_u32(end+16)
	var names := {}
	var entries := data.decode_u16(end+10)
	if entries>2048: return {}
	for i in entries:
		if at+46>end or data.decode_u32(at)!=0x02014b50: return {}
		var n := data.decode_u16(at+28)
		var local := data.decode_u32(at+42)
		if n<1 or n>1024 or at+46+n>end or local+30+n>at or data.decode_u32(local)!=0x04034b50 or data.decode_u16(local+26)!=n: return {}
		var raw := data.slice(at+46,at+46+n)
		var path := decode_name(raw,data.decode_u16(at+8)&2048!=0).replace("\\","/").to_lower()
		var key := str(i).lpad(n,"0")
		var length := data.decode_u32(at+24)
		if key.length()==n:
			for j in n:
				data[at+46+j] = key.unicode_at(j)
				data[local+30+j] = key.unicode_at(j)
			if path.get_extension() in TAKEN and length<=MAX_FILE:
				names[path] = [key,length]
		at += 46+n+data.decode_u16(at+30)+data.decode_u16(at+32)
	return names

# What this pass needs of a pack: the packs inside, the models to choose from, or one model with its textures.
func wanted(name: String, size: int, prefix: String, depth: int, selected: String) -> bool:
	if not name.get_extension() in TAKEN or size>MAX_FILE: return false
	var full := prefix+name
	if name.get_extension() in PACKS: return selected=="" or selected.begins_with(full+"|")
	if selected!="": return selected.get_slice_count("|")==depth+1 and selected.begins_with(prefix) and (selected==full or not name.ends_with(".pmx"))
	var stem := name.get_file().get_basename()
	return name.ends_with(".pmx") and size>=350000 and not (stem.contains("碰撞") or stem.contains("翅膀") or stem.contains("武器"))

func scan(data: PackedByteArray, prefix := "", depth := 0, selected := ""):
	if depth>2 or count>=24 or data.size()>remaining: return
	count += 1
	remaining -= data.size()
	var packed := Rar.fits(data)
	var names: Dictionary = Rar.new().aliases(data) if packed else aliases(data)
	var budget := remaining
	for name in names.keys():
		var size: int = names[name][1]
		if size>budget or not wanted(name,size,prefix,depth,selected): names.erase(name)
		else: budget -= size
	if names.is_empty(): return
	var tmp := "user://.preview-%d-%d-%d"%[OS.get_process_id(),get_instance_id(),count]
	var f := FileAccess.open(tmp+".zip",FileAccess.WRITE)
	if not f: return
	f.store_buffer(data)
	f.close()
	if packed:
		DirAccess.make_dir_absolute(tmp)
		Rar.unpack(tmp+".zip",tmp,names.values().map(func(entry): return entry[0]))
		DirAccess.remove_absolute(tmp+".zip")
		for name in names: accept(name,FileAccess.get_file_as_bytes(tmp.path_join(names[name][0])),prefix,depth,selected)
		for file in DirAccess.get_files_at(tmp): DirAccess.remove_absolute(tmp.path_join(file))
		DirAccess.remove_absolute(tmp)
		return
	var zip := ZIPReader.new()
	if zip.open(tmp+".zip")==OK:
		for name in names: accept(name,zip.read_file(names[name][0]),prefix,depth,selected)
		zip.close()
	DirAccess.remove_absolute(tmp+".zip")

func accept(name: String, bytes: PackedByteArray, prefix: String, depth: int, selected: String):
	var full := prefix+name
	if name.get_extension() in PACKS:
		scan(bytes,full+"|",depth+1,selected)
		return
	remaining -= bytes.size()
	if selected!="": files[name] = bytes
	elif bytes.size()>20 and bytes.decode_u32(0)==0x20584d50 and has_spine(bytes):
		variants.append({"path":full,"skin":["皮肤","时装","泳装","skin"].any(func(word): return full.contains(word)),"size":bytes.size()})

func read(path: String, selected := ""):
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>384*1024*1024: return
	scan(f.get_buffer(f.get_length()),"",0,selected)
	variants.sort_custom(func(a,b): return not a.skin if a.skin!=b.skin else a.size>b.size)

func has_spine(data: PackedByteArray) -> bool:
	var spine := "上半身".to_utf16_buffer() if data[9]==0 else "上半身".to_utf8_buffer()
	var pos := data.find(spine[0])
	while pos>=0:
		if data.slice(pos,pos+spine.size())==spine: return true
		pos = data.find(spine[0],pos+1)
	return false
