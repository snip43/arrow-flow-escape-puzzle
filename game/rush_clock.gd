extends RefCounted

# The full paid board lives in the profile. While idle only the integer tick
# changes. Two checksummed records keep a previous complete tick during a write.
const WIDTH := 40
const Guard := preload("res://game/profile_write_guard.gd")
var lock := ""
var lease_directory := ""
var stream: FileAccess
var identity := ""
var tick := -1
var slot := 0

# FIX2 time rows keep their original offsets. A paid group adds fixed-size
# commit records after them. A short final write cannot overwrite its predecessor.
const FRAME:=16384
var writer:=""
var reservation_attempted:=false
var pending:={}
var frames:=0

func reserve(directory:String) -> void:
	# Try once per idle interval. Contention must not cause a lock probe
	# on every frame. An actual release still uses begin_write directly.
	if reservation_attempted: return
	reservation_attempted=true
	begin_write(directory)

func end_write() -> void:
	reservation_attempted=false
	if writer!="": Guard.release(writer)
	writer=""

func begin_write(directory:String) -> bool:
	if lock=="" or stream==null: return false
	if writer=="": writer=Guard.take(directory)
	return writer!=""

static func has_journal(directory:String, use:Dictionary) -> bool:
	if use.get("board",{}).is_empty(): return false
	var id:=key(use.receipt,use.board)
	var f:=FileAccess.open(path(directory,id),FileAccess.READ)
	if f==null or f.get_length()<2*WIDTH or f.get_length()>=2*WIDTH+FRAME: return true
	return not valid_tail(f,id,0)

static func header(id:String,number:int) -> PackedByteArray:
	return ("rush-input-v1/%s/%d"%[id,number]).sha256_buffer()

# Only an identifiable, incomplete suffix may be ignored. A complete but
# corrupted record must block recovery, even if the prior one still verifies.
static func valid_tail(f:FileAccess,id:String,number:int) -> bool:
	var offset:=2*WIDTH+number*FRAME
	var size:=f.get_length()-offset
	if size==0: return true
	if size<0 or size>=FRAME: return false
	f.seek(offset)
	return f.get_buffer(mini(32,size))==header(id,number).slice(0,mini(32,size))

func frame_bytes(group:Dictionary,number:int) -> PackedByteArray:
	var text:=JSON.stringify(group)
	var data:=header(identity,number)
	data.append_array(text.to_utf8_buffer())
	if data.size()>FRAME-32: return PackedByteArray()
	var padding:=PackedByteArray()
	padding.resize(FRAME-32-data.size())
	padding.fill(0)
	data.append_array(padding)
	data.append_array(("%s/%d/%s"%[identity,number,text]).sha256_buffer())
	return data

func read_group(number:int) -> Dictionary:
	stream.seek(2*WIDTH+number*FRAME)
	var data:=stream.get_buffer(FRAME)
	if data.size()!=FRAME: return {}
	var body:=data.slice(32,FRAME-32)
	var end:=body.find(0)
	var text:=body.slice(0,end if end>=0 else body.size()).get_string_from_utf8()
	var group=JSON.parse_string(text)
	if not group is Dictionary or group.is_empty() or frame_bytes(group,number)!=data: return {}
	return group

func append(group:Dictionary) -> bool:
	if writer=="" or stream==null or frames>=256: return false
	var bytes:=frame_bytes(group,frames)
	if bytes.is_empty() or stream.get_length()>=2*WIDTH+(frames+1)*FRAME: return false
	stream.seek(2*WIDTH+frames*FRAME)
	stream.store_buffer(bytes)
	stream.flush()
	if stream.get_error()!=OK: return false
	stream.seek(2*WIDTH+frames*FRAME)
	if stream.get_buffer(FRAME)!=bytes: return false
	frames+=1
	pending=group
	return true

func acquire(directory: String) -> bool:
	var lease := "user://rush_session_"+directory.sha256_text().left(16)
	if lock!="": return lease==lease_directory
	if DirAccess.make_dir_recursive_absolute(lease)!=OK: return false
	lock=Guard.take(lease)
	lease_directory=lease
	return not lock.is_empty()

func release() -> void:
	close_file()
	if not lock.is_empty():
		Guard.release(lock)
		DirAccess.remove_absolute(lease_directory)
		lock=""

func close_file() -> void:
	end_write()
	pending={}
	frames=0
	if stream!=null: stream.close()
	stream=null
	identity=""
	tick=-1

static func key(receipt:String, board:Dictionary) -> String:
	return (receipt+"/"+JSON.stringify(board)).sha256_text()

static func path(directory:String, id:String) -> String:
	return directory.path_join("rush_"+id.left(24)+".clock")

static func row(id:String,value:int) -> PackedByteArray:
	var bytes:=PackedByteArray()
	bytes.resize(8)
	bytes.encode_s64(0,value)
	bytes.append_array((id+"/"+str(value)).sha256_buffer())
	return bytes

func prepare(directory:String, receipt:String, board:Dictionary) -> bool:
	if lock.is_empty() or board.is_empty(): return false
	var id:=key(receipt,board)
	var name:=path(directory,id)
	var existing:=FileAccess.file_exists(name)
	if existing:
		# Retry before publishing a previously staged board. It could not
		# legitimately advance until its primary profile revision committed.
		var pair:=FileAccess.get_file_as_bytes(name)
		return pair==row(id,board.tick)+row(id,board.tick)
	var tmp:=name+".tmp"
	var file:=FileAccess.open(tmp,FileAccess.WRITE)
	if file==null:return false
	var data:=row(id,board.tick)+row(id,board.tick)
	file.store_buffer(data)
	file.flush()
	var ok:=file.get_error()==OK
	file.close()
	return ok and FileAccess.get_file_as_bytes(tmp)==data and DirAccess.rename_absolute(tmp,name)==OK

func attach(directory:String, receipt:String, board:Dictionary) -> bool:
	if lock.is_empty() or board.is_empty(): return false
	close_file()
	identity=key(receipt,board)
	stream=FileAccess.open(path(directory,identity),FileAccess.READ_WRITE)
	if stream==null or stream.get_length()<2*WIDTH:return false
	frames=floori(float(stream.get_length()-2*WIDTH)/FRAME)
	if frames>256 or not valid_tail(stream,identity,frames): return false
	if frames>0:
		for number in frames:
			pending=read_group(number)
			if pending.is_empty() or pending.get("identity")!=identity or not pending.get("base") is Dictionary: return false
			for field in ["board","geometry","catalog"]:
				if pending.base.get(field)!=board.get(field): return false
	for index in 2:
		stream.seek(index*WIDTH)
		var data:=stream.get_buffer(WIDTH)
		if data.size()!=WIDTH: continue
		var value:=data.decode_s64(0)
		if value<board.tick or value>2147483647 or data!=row(identity,value):continue
		if value>=tick:
			tick=value
			slot=index
	return tick>=board.tick

func advance(next:int) -> bool:
	if not pending.is_empty() or stream==null or tick<0 or next<tick or next>2147483647:return false
	if next==tick:return true
	var dest:=1-slot
	var bytes:=row(identity,next)
	stream.seek(dest*WIDTH)
	stream.store_buffer(bytes)
	stream.flush()
	if stream.get_error()!=OK:return false
	stream.seek(dest*WIDTH)
	if stream.get_buffer(WIDTH)!=bytes:return false
	slot=dest
	tick=next
	return true
