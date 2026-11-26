1. **Close the pet** if it's running: right-click its tray icon → **Quit**. Windows won't let the export overwrite an exe that's running.
2. **Open PowerShell:** press the **Windows key**, type `PowerShell`, and press **Enter**. A window with a blinking cursor opens.
3. **Paste the command:** copy this line, then right-click in the PowerShell window to paste it:


```
& "E:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --path "E:\MLDesk_Re" --export-release "Windows Desktop" "E:/MLDesk_Re/build/ML Desk.exe"
```

4. **Press Enter.** It prints progress lines and takes a few seconds. It's done when the cursor comes back.
5. **Run the new build:** open `E:\MLDesk_Re\build` and double-click `ML Desk.exe`. If Smart App Control blocks it, repeat steps 3–5 to get a fresh file.