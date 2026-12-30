extends RefCounted

# Reads RAR 5 with the tar that comes with Windows (libarchive). That one skips every name it cannot
# write in the language of the system, so in a private copy all names are replaced by numbers. The
# copy also keeps files from leaving the folder they are unpacked to.
const SIGN := [0x52,0x61,0x72,0x21,0x1a,0x07,0x01,0x00]
static var table := PackedInt64Array()
var data: PackedByteArray
var pos := 0
var failed := false

static func fits(bytes: PackedByteArray) -> bool:
	if bytes.size()<32: return false
	for i in SIGN.size():
		if bytes[i]!=SIGN[i]: return false
	return true

static func crc(bytes: PackedByteArray) -> int:
	if table.is_empty():
		var made := PackedInt64Array()
		for n in 256:
			var v := n
			for k in 8: v = (v>>1)^0xedb88320 if v&1 else v>>1
			made.append(v)
		table = made
	var sum := 0xffffffff
	for b in bytes: sum = (sum>>8)^table[(sum^b)&255]
	return sum^0xffffffff

# Seven bits a byte, the lowest first.
func number() -> int:
	var value := 0
	for k in 9:
		if pos>=data.size(): break
		var b := data[pos]
		pos += 1
		value |= (b&127)<<(k*7)
		if b<128: return value
	failed = true
	return 0

func is_link(from: int, to: int) -> bool:
	pos = from
	while pos<to and not failed:
		var size := number()
		var next := pos+size
		if number()==5: return true
		if next<=pos-1: return true
		pos = next
	return failed

# Renames in place. Path in small letters -> [number, unpacked size].
func aliases(bytes: PackedByteArray) -> Dictionary:
	data = bytes
	pos = SIGN.size()
	var names := {}
	for i in 4096:
		var start := pos
		if start+7>data.size(): break
		pos += 4
		var size := number()
		var body := pos
		var end := body+size
		if failed or size<2 or size>65536 or end>data.size(): return {}
		var type := number()
		var flags := number()
		var extra := number() if flags&1 else 0
		var packed := number() if flags&2 else 0
		if failed or extra>size or packed<0 or end+packed>data.size(): return {}
		if type==4: return {}
		if type==5: break
		if type==2:
			var kind := number()
			var length := number()
			number()
			pos += (4 if kind&2 else 0)+(4 if kind&4 else 0)
			number()
			number()
			var n := number()
			var at := pos
			if failed or n<1 or at+n>end: return {}
			var path := data.slice(at,at+n).get_string_from_utf8().replace("\\","/").to_lower()
			var key := str(i).lpad(n,"0")
			if key.length()==n:
				for j in n: data[at+j] = key.unicode_at(j)
				data.encode_u32(start,crc(data.slice(start+4,end)))
				# Folders, sizes that are not known, parts of a set and links are left alone.
				if not kind&9 and not flags&24 and not is_link(end-extra,end): names[path] = [key,length]
		pos = end+packed
	return names

static func unpack(archive: String, folder: String, keys: Array) -> bool:
	var tool := OS.get_environment("SystemRoot").path_join("System32/tar.exe") if OS.get_name()=="Windows" else "bsdtar"
	var args := PackedStringArray(["-xf",ProjectSettings.globalize_path(archive),"-C",ProjectSettings.globalize_path(folder)])
	args.append_array(PackedStringArray(keys))
	return OS.execute(tool,args)==0
