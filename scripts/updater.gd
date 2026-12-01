extends Node
## Autoload: keeps an installed copy of From the Ranks current.
##
## On launch the Windows build reads version.json from the download page. If a
## newer version is listed it downloads that zip, checks its SHA-256 and writes
## the new exe beside the running one as FromTheRanks-update.exe. A running exe can't
## be overwritten (Godot holds it open for its data), so the new exe finishes
## the job itself: started with --finish-update, it waits for the old one to
## close, copies itself over FromTheRanks.exe and starts it. On the title screen that
## happens at once; mid-battle it waits for the next launch, when FromTheRanks.exe
## sees the update waiting and hands over to it.
##
## Off in the editor, in tests and renders, on other systems, and with
## --no-update. --update-dry=DIR runs the check and download on any system but
## writes the new files into DIR instead of installing; --pretend-version=X
## makes it believe the running version is X; --update-info=FILE (dry only)
## reads version.json from a file.

signal status_changed(text: String)

const INFO_URLS := ["https://deforddm.github.io/from-the-ranks-3d/version.json",
	"https://raw.githubusercontent.com/deforddm/from-the-ranks-3d/main/version.json"]
const URL_START := "https://raw.githubusercontent.com/deforddm/from-the-ranks-3d/"
const URL_END := "/FromTheRanks-windows.zip"
const ZIP_TMP := "user://update.zip"
const PENDING := "user://update_pending.cfg"
const UPDATE_EXE := "FromTheRanks-update.exe"

var state := "idle"     # idle, checking, current, available, downloading, unpacking, ready, failed
var status := ""
var info: Dictionary = {}
var dry_dir := ""
var info_file := ""
var running_version := ""
var target_exe := ""      # with --finish-update: the FromTheRanks.exe to replace
var _http: HTTPRequest

func _ready() -> void:
	running_version = Game.VERSION
	var off := false
	var finish := false
	for a in OS.get_cmdline_user_args():
		if a == "--no-update":
			off = true
		elif a == "--finish-update":
			finish = true
		elif a.begins_with("--target="):
			target_exe = a.substr(9)
		elif a.begins_with("--update-dry="):
			dry_dir = a.substr(13)
		elif a.begins_with("--update-info="):
			info_file = a.substr(14)
		elif a.begins_with("--pretend-version="):
			running_version = a.substr(18)
	var installed := OS.has_feature("windows") and OS.has_feature("template")
	if installed and finish:
		Game.mode = "updating"
		_finish.call_deferred()
		return
	if installed and _hand_over():
		return
	if off:
		return
	if dry_dir == "":
		if not installed:
			return
		if Game.selftest or Game.autoplay or Game.shots_dir != "":
			return
	_http = HTTPRequest.new()
	_http.max_redirects = 8
	_http.timeout = 30.0
	add_child(_http)
	if dry_dir != "":
		_test_proxy()
	check.call_deferred()

func _test_proxy() -> void:
	## Dry runs only: go out through the build machine's proxy, if it has one.
	var px := OS.get_environment("HTTPS_PROXY")
	if px == "":
		return
	var hp := px.split("://")[-1].split("@")[-1].trim_suffix("/").split(":")
	_http.set_https_proxy(hp[0], int(hp[1]) if hp.size() > 1 else 80)
	var ca := X509Certificate.new()
	if FileAccess.file_exists("/root/.ccr/ca-bundle.crt") and ca.load("/root/.ccr/ca-bundle.crt") == OK:
		_http.set_tls_options(TLSOptions.client(ca))

func _say(st: String, text: String) -> void:
	state = st
	status = text
	status_changed.emit(text)
	if dry_dir != "":
		print("update: ", st, ": ", text)

static func newer(a: String, b: String) -> bool:
	## True when version a is later than version b ("0.16" > "0.15", "1.2" > "0.99").
	var pa := a.split(".")
	var pb := b.split(".")
	for i in range(maxi(pa.size(), pb.size())):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false

# ---------------------------------------------------------------- checking

func check() -> void:
	_say("checking", "Checking for a new version…")
	var res: Array = []
	if dry_dir != "" and info_file != "":
		res = [HTTPRequest.RESULT_SUCCESS, 200, [], FileAccess.get_file_as_bytes(info_file)]
	for u in ([] if not res.is_empty() else INFO_URLS):
		if _http.request(str(u) + "?t=%d" % int(Time.get_unix_time_from_system())) != OK:
			continue
		res = await _http.request_completed
		if int(res[0]) == HTTPRequest.RESULT_SUCCESS and int(res[1]) == 200:
			break
		if dry_dir != "":
			print("update: ", u, " gave result %d, http %d" % [int(res[0]), int(res[1])])
		res = []
	if res.is_empty():
		_say("failed", "")
		return
	var parsed: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("version") or not parsed.has("url"):
		_say("failed", "")
		return
	info = parsed
	var v := str(info["version"])
	var url := str(info["url"])
	# only ever fetch our own builds, from the one place they are published
	if not url.begins_with(URL_START) or not url.ends_with(URL_END) or url.contains(".."):
		_say("failed", "")
		return
	if not newer(v, running_version):
		_say("current", "")
		return
	if not bool(Game.settings.get("auto_update", true)) and dry_dir == "":
		_say("available", "Version %s is out. Update in Settings." % v)
		return
	download()

func download() -> void:
	var v := str(info["version"])
	_say("downloading", "Downloading version %s…" % v)
	_http.download_file = ZIP_TMP
	_http.timeout = 0.0
	if _http.request(str(info["url"])) != OK:
		_fail(v)
		return
	_progress(v)
	var res: Array = await _http.request_completed
	state = "unpacking"
	_http.download_file = ""
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		_fail(v)
		return
	_unpack(v)

func _progress(v: String) -> void:
	## Report the download's progress twice a second until it ends.
	while state == "downloading":
		await get_tree().create_timer(0.5).timeout
		var total := _http.get_body_size()
		if state == "downloading" and total > 0:
			_say("downloading", "Downloading version %s…  %d%%" % [v, int(100.0 * _http.get_downloaded_bytes() / total)])

func _fail(v: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ZIP_TMP))
	_say("failed", "Couldn't fetch version %s. Get it from the download page." % v)

func _unpack(v: String) -> void:
	var zip_path := ProjectSettings.globalize_path(ZIP_TMP)
	if info.has("zip_sha256") and FileAccess.get_sha256(zip_path) != str(info["zip_sha256"]):
		_fail(v)
		return
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		_fail(v)
		return
	var exe := zr.read_file("FromTheRanks/FromTheRanks.exe")
	var extras := {}
	for f in ["README.txt", "CREDITS.txt"]:
		if zr.file_exists("FromTheRanks/" + f):
			extras[f] = zr.read_file("FromTheRanks/" + f)
	zr.close()
	DirAccess.remove_absolute(zip_path)
	if exe.size() < 1000000:
		_fail(v)
		return
	var dir := dry_dir if dry_dir != "" else OS.get_executable_path().get_base_dir()
	if dry_dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
		var fd := FileAccess.open(dir.path_join("FromTheRanks.exe"), FileAccess.WRITE)
		if fd == null:
			_say("failed", "Can't write to %s." % dir)
			return
		fd.store_buffer(exe)
		fd.close()
		_say("ready", "Version %s unpacked into %s (%d bytes)." % [v, dir, exe.size()])
		return
	# Write the new exe beside this one. If that name is held (an older update
	# still locked, or a scanner looking at it), try a fresh name; if the whole
	# folder refuses, stage it in its own data folder, which is always ours.
	var fresh := ""
	var tries := [dir.path_join(UPDATE_EXE), dir.path_join("FromTheRanks-update-%s.exe" % v),
		ProjectSettings.globalize_path("user://updates").path_join("FromTheRanks-%s.exe" % v)]
	var errs: Array = []
	for path in tries:
		if path.begins_with(ProjectSettings.globalize_path("user://updates")):
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		var fa := FileAccess.open(path, FileAccess.WRITE)
		if fa == null:
			errs.append(FileAccess.get_open_error())
			continue
		fa.store_buffer(exe)
		fa.close()
		if FileAccess.get_size(path) == exe.size():
			fresh = path
			break
		errs.append(-1)
	if fresh == "":
		_say("failed", "Version %s is out, but it couldn't be saved (error %s). Get it from the download page." % [v, "/".join(errs.map(func(e): return str(e)))])
		return
	for f in extras:
		var fe := FileAccess.open(dir.path_join(f), FileAccess.WRITE)
		if fe != null:
			fe.store_buffer(extras[f])
			fe.close()
	var target := OS.get_executable_path()
	if target.get_file() != "FromTheRanks.exe" and target_exe != "":
		target = target_exe
	var cf := ConfigFile.new()
	cf.set_value("update", "version", v)
	cf.set_value("update", "exe", fresh)
	cf.set_value("update", "target", target)
	cf.save(PENDING)
	if Game.mode == "menu":
		_say("ready", "Version %s is in. Starting it…" % v)
		await get_tree().create_timer(1.0).timeout
		OS.create_process(fresh, ["--finish-update", "--target=" + target])
		get_tree().quit()
	else:
		_say("ready", "Version %s is ready. It starts the next time you open From the Ranks." % v)

# ---------------------------------------------------------------- installing

func _pending() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(PENDING) != OK:
		return {}
	var d := {"version": str(cf.get_value("update", "version", "")), "exe": str(cf.get_value("update", "exe", "")),
		"target": str(cf.get_value("update", "target", ""))}
	if d["exe"] == "":
		# written by 0.24 or older: the update sits beside us under the old name
		d["exe"] = OS.get_executable_path().get_base_dir().path_join(UPDATE_EXE)
	return d

func _hand_over() -> bool:
	## FromTheRanks.exe starting: if a newer update is waiting, let it install itself;
	## otherwise tidy away what an earlier update left.
	var me := OS.get_executable_path()
	var pend := _pending()
	if not pend.is_empty() and me != pend["exe"] and FileAccess.file_exists(pend["exe"]) and newer(pend["version"], Game.VERSION):
		Game.mode = "updating"
		OS.create_process(pend["exe"], ["--finish-update", "--target=" + me])
		get_tree().quit.call_deferred()
		return true
	if not pend.is_empty() and me == pend["exe"]:
		return false     # we are the staged copy, run as the game
	_tidy(me)
	if not pend.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PENDING))
	return false

func _tidy(me: String) -> void:
	## Remove update copies left beside us or staged in the data folder.
	var dir := me.get_base_dir()
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("FromTheRanks-update") and f.ends_with(".exe") and dir.path_join(f) != me:
			DirAccess.remove_absolute(dir.path_join(f))
	var staged := ProjectSettings.globalize_path("user://updates")
	if DirAccess.dir_exists_absolute(staged):
		for f in DirAccess.get_files_at(staged):
			if staged.path_join(f) != me:
				DirAccess.remove_absolute(staged.path_join(f))

func _finish() -> void:
	## Running as the downloaded update: copy ourselves over FromTheRanks.exe once the
	## old copy has closed, then start it and step aside. If FromTheRanks.exe can't be
	## replaced, run this copy as the game instead, and try again next launch.
	var me := OS.get_executable_path()
	var target := target_exe if target_exe != "" else me.get_base_dir().path_join("FromTheRanks.exe")
	if target == me:
		_run_here("")
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	var copied := false
	for i in range(30):
		await get_tree().create_timer(0.5).timeout
		if DirAccess.copy_absolute(me, target) == OK and FileAccess.get_size(target) == FileAccess.get_size(me):
			copied = true
			break
	if copied:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PENDING))
		OS.create_process(target, [])
		get_tree().quit()
		return
	_run_here("Version %s is running from the game's data folder: Windows wouldn't let it replace FromTheRanks.exe. It tries again next time." % Game.VERSION)

func _run_here(note: String) -> void:
	## Play on from this copy.
	Game.mode = "menu"
	Game.apply_window()
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	if note != "":
		_say("current", note)
	get_tree().change_scene_to_file.call_deferred(ProjectSettings.get_setting("application/run/main_scene"))
