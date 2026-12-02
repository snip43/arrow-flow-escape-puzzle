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
	if stream==null or stream.get_length()!=2*WIDTH:return false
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
	if stream==null or tick<0 or next<tick or next>2147483647:return false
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
