# WindowCapture

Takes pictures of any window from PureBasic, even when other windows cover it. It's one include file, `WindowCapture.pbi`, with no DLL.

Use it for a webcam program, a recorder, a live preview or a screenshot. Only new pictures are handed over, already scaled to the size you want.

## What you need

- PureBasic for Windows, 64-bit. Tested with 6.41.
- Windows 10 version 2004 or later for the fast method (Windows.Graphics.Capture). On older versions it uses a slower backup method (PrintWindow).

## Example

Saves a picture of the frontmost window of another program:

```purebasic
EnableExplicit
XIncludeFile "WindowCapture.pbi"
UsePNGImageEncoder()

Define NewList windows.WinCap_Window(), *cap, file$

If WinCap_Windows(windows()) = 0
  End
EndIf
FirstElement(windows())                         ; the one in front

*cap = WinCap_Open(windows()\handle, 1280, 720)
If WinCap_GrabImage(*cap, 0, 2000) = #WinCap_NewPicture
  file$ = GetTemporaryDirectory() + "window.png"
  SaveImage(0, file$, #PB_ImagePlugin_PNG)
  MessageRequester(windows()\title, "Saved as " + file$)
Else
  MessageRequester("No picture", WinCap_Report(*cap))
EndIf
WinCap_Close(*cap)
```

For live pictures, call `WinCap_Grab` again and again in a thread. `WindowCaptureTest.pb` shows how, with two windows at once.

## Functions

| Function | What it does |
|---|---|
| `WinCap_Open(hwnd, width, height)` | Returns a capture, or 0. Width and height are the size of the pictures. |
| `WinCap_Close(*cap)` | Stops and frees everything. |
| `WinCap_Grab(*cap, *picture, waitMs)` | Puts a picture in memory: 24-bit blue, green, red, top line first, no padding, `width * height * 3` bytes. Waits up to `waitMs` for a new one. |
| `WinCap_GrabImage(*cap, image, waitMs)` | The same, into a PureBasic image. The image is made or resized if needed. |
| `WinCap_SetWindow(*cap, hwnd)` | Another window, with the same settings. |
| `WinCap_SetSize(*cap, width, height)` | Another picture size. |
| `WinCap_SetArea(*cap, area, child)` | `#WinCap_Contents` (to begin with), `#WinCap_WholeWindow`, or `#WinCap_Child` for one window inside it, such as the page in a browser. |
| `WinCap_SetCrop(*cap, left, top, right, bottom)` | Takes real pixels off the edges. |
| `WinCap_SetFit(*cap, fit)` | `#WinCap_Fit` with bars (to begin with), `#WinCap_Fill` trims, `#WinCap_Stretch` distorts. |
| `WinCap_SetBarColor(*cap, color)` | The color of the bars, from `RGB()`. |
| `WinCap_SetPointer(*cap, show)` | Shows the mouse pointer in the picture. Hidden to begin with. |
| `WinCap_SetMethod(*cap, method)` | `#WinCap_Automatic` (to begin with), `#WinCap_NewMethod` or `#WinCap_BackupMethod`. |
| `WinCap_Method(*cap)` | Which method is in use, 0 before the first picture. |
| `WinCap_RenderMs(*cap)` | How long the last picture took, in milliseconds. |
| `WinCap_Report(*cap)` | A line of details for when something doesn't work. |
| `WinCap_IsBlack(*picture, width, height)` | True if a picture is all black, or nearly. |
| `WinCap_Windows(windows())` | Lists the windows a person would recognize: handle, title, program, class and size. |
| `WinCap_Children(hwnd, children())` | Lists the windows inside a window, for `#WinCap_Child`. |
| `WinCap_WindowAtPointer()` and `WinCap_ChildAtPointer(hwnd)` | For letting people point at a window. |

`WinCap_Grab` and `WinCap_GrabImage` return:

| Result | Meaning |
|---|---|
| `#WinCap_NewPicture` (1) | There's a new picture. |
| `#WinCap_NothingNew` (0) | The window hasn't changed. Keep using the last picture. |
| `#WinCap_Failed` (-1) | It couldn't be captured, the crop leaves nothing, or the child window is gone. |
| `#WinCap_Minimized` (-2) | The window is minimized or hidden. |
| `#WinCap_Closed` (-3) | The window is gone, or none was set. |

## Threads

- You can have several captures at once, each in its own thread.
- For one capture, call `WinCap_Grab`, `WinCap_GrabImage`, `WinCap_SetSize` and `WinCap_Close` from one thread at a time. Turn on "Create threadsafe executable".
- The other functions can be called from any thread while the capture runs. The next picture has the new settings, even if the window is still.

## Good to know

- The backup method gives a picture every time you ask, up to about 60 a second, even if nothing changed. It never shows the mouse pointer.
- Minimized windows can't be captured. Neither can windows that don't allow it, such as some video players: they come out black.
- On Windows 11, a window's rounded corners come out black. With `#WinCap_WholeWindow`, so does most of the thin line around it.
- Windows 10 draws a yellow line around a window while it's captured. It isn't in the picture. On Windows 11 it's turned off.
- Pictures have ordinary 8-bit color. HDR isn't handled.
- Whole screens can't be captured, only windows.

## Speed

On one fast PC with Windows 11, for a 2400 x 1520 window made into 1280 x 720 pictures:

| | New method | Backup method |
|---|---|---|
| PureBasic's C backend | 0.8 ms a picture | 42 ms |
| PureBasic's ASM backend | 1.1 ms | 42 ms |

Both backends work and pass the same tests.

## Building

Run `build.cmd`. It expects PureBasic in `C:\Program Files\PureBasic` and makes `Executables\WindowCaptureTest.exe`, a program to try everything by hand.

`build.cmd test` also runs the automatic tests. They take about 2 minutes, show a few windows, and compare every pixel with the screen and with `Tests\PptCapture.pbi`, the older code this was made from.

In the PureBasic IDE, open `WindowCaptureTest.pb`, choose Compiler, Compiler Options, and turn on "Enable DPI aware executable" and "Create threadsafe executable".

## Not tested

Windows 10, screens with HDR, two screens with different scaling, and what happens when the graphics driver restarts.

## License

MIT, see [LICENSE](LICENSE).
