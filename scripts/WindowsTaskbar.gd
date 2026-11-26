extends RefCounted
# Keeps the pet's windows off the Windows taskbar (and out of Alt+Tab), so it only shows in
# the system tray. Godot has no window flag for this, so one hidden PowerShell helper runs
# alongside the pet: for each window handle it receives on its input, it turns
# WS_EX_APPWINDOW off and WS_EX_TOOLWINDOW on, then removes the existing taskbar button.
# Godot creates a new native window each time a pop-up is shown, so pop-ups are sent again
# on every show. The helper exits by itself when the pet closes its input.

const SCRIPT := """
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class MLDeskTaskbar {
	[ComImport, Guid("56FDF342-FD6D-11d0-958A-006097C9A090"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface ITaskbarList {
		void HrInit(); void AddTab(IntPtr hwnd); void DeleteTab(IntPtr hwnd);
		void ActivateTab(IntPtr hwnd); void SetActiveAlt(IntPtr hwnd);
	}
	[ComImport, Guid("56FDF344-FD6D-11d0-958A-006097C9A090")]
	class TaskbarList {}
	[DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] static extern IntPtr GetWindowLongPtr(IntPtr h, int i);
	[DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern IntPtr SetWindowLongPtr(IntPtr h, int i, IntPtr v);
	[DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
	[DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
	public static void SetShown(long value, bool shown) {
		IntPtr hwnd = new IntPtr(value);
		if (IsWindow(hwnd)) ShowWindow(hwnd, shown ? 4 : 0);  // SW_SHOWNOACTIVATE : SW_HIDE
	}
	const int GWL_EXSTYLE = -20;
	const long WS_EX_APPWINDOW = 0x40000;
	const long WS_EX_TOOLWINDOW = 0x80;
	static ITaskbarList taskbar;
	public static void Hide(long value) {
		IntPtr hwnd = new IntPtr(value);
		if (!IsWindow(hwnd)) return;
		long style = GetWindowLongPtr(hwnd, GWL_EXSTYLE).ToInt64();
		SetWindowLongPtr(hwnd, GWL_EXSTYLE, new IntPtr((style & ~WS_EX_APPWINDOW) | WS_EX_TOOLWINDOW));
		if (taskbar == null) { taskbar = (ITaskbarList)new TaskbarList(); taskbar.HrInit(); }
		taskbar.DeleteTab(hwnd);
	}
}
'@
# Each input line is "<command> <window handle>".
while ($true) {
	$line = [Console]::In.ReadLine()
	if ($null -eq $line) { break }
	$parts = $line.Trim().Split(' ')
	$value = 0L
	if ($parts.Count -ne 2 -or -not [long]::TryParse($parts[1], [ref]$value)) { continue }
	try {
		switch ($parts[0]) {
			'taskbar' { [MLDeskTaskbar]::Hide($value) }
			'hide' { [MLDeskTaskbar]::SetShown($value, $false) }
			'show' { [MLDeskTaskbar]::SetShown($value, $true) }
		}
	} catch {}
}
"""

var _pipe: FileAccess
var _pid := -1


static func is_supported() -> bool:
	return OS.get_name() == "Windows" and DisplayServer.get_name() == "Windows"


# Native window handle (HWND) of a Godot window, or 0 when it has none (e.g. hidden).
static func window_handle(window: Window) -> int:
	if window == null or not window.visible:
		return 0
	var window_id := window.get_window_id()
	if window_id == DisplayServer.INVALID_WINDOW_ID:
		return 0
	return DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, window_id)


func start() -> void:
	if _pipe != null or not is_supported():
		return
	var encoded := Marshalls.raw_to_base64(SCRIPT.to_utf16_buffer())
	var process := OS.execute_with_pipe("powershell.exe", [
		"-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-EncodedCommand", encoded,
	], false)
	if process.is_empty():
		push_warning("Could not start the taskbar helper; the pet keeps its taskbar button.")
		return
	_pipe = process["stdio"]
	_pid = process["pid"]


func is_running() -> bool:
	return _pipe != null


func hide_window(window: Window) -> void:
	_send("taskbar", window)


# Really hides/shows a window on screen. Godot ignores hide() on its main window, so the
# pet window is hidden this way instead.
func set_window_shown(window: Window, shown: bool) -> void:
	_send("show" if shown else "hide", window)


func _send(command: String, window: Window) -> void:
	if _pipe == null:
		return
	var handle := window_handle(window)
	if handle == 0:
		return
	_pipe.store_line("%s %d" % [command, handle])
	_pipe.flush()


func stop() -> void:
	if _pipe != null:
		_pipe.close()
		_pipe = null
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
