; =============================================================================
;  WindowCaptureTest  -  try WindowCapture.pbi by hand
;
;  Choose a window and see it live. The controls are for the first window. The second one shows that two captures can
;  run at once. Each has its own thread, and the controls call the WinCap_Set... functions while it runs.
;
;  Compiler options:  x64, thread-safe, DPI aware. The C backend with the optimizer is a little faster.
; =============================================================================
EnableExplicit
XIncludeFile "WindowCapture.pbi"
UsePNGImageEncoder()

#W = 1280                                  ; the size of the pictures
#H = 720

Enumeration 1
  #MainWindow
  #WindowLabel
  #WindowList
  #Refresh
  #Picker
  #AreaLabel
  #Area
  #InnerList
  #FitLabel
  #Fit
  #BarColor
  #CropLabel
  #CropL
  #CropT
  #CropR
  #CropB
  #ResetCrop
  #Pointer
  #MethodLabel
  #Method
  #SecondLabel
  #SecondList
  #Save
  #Preview1
  #Preview2
  #Speed1
  #Speed2
EndEnumeration

Enumeration #PB_Event_FirstCustomValue
  #NewPicture
EndEnumeration

Structure View                             ; one capture, with its thread
  *cap
  thread.i
  gadget.i
  lock.i
  *picture                                 ; the newest finished picture
  result.l                                 ; what WinCap_Grab said last
  have.l                                   ; there's a picture
  posted.l                                 ; the window has been told about it
  count.l                                  ; for the speed line, since the last time it was shown
  sum.d
  most.d
EndStructure

Global Dim gView.View(1)
Global gStop, gScale.d = 1, gPicking, gBarColor, gWindow.i, gOldBox.i

Declare.i Chosen(gadget)

Procedure S(v)                             ; follows the size of the letters, if someone made them larger
  ProcedureReturn Int(v * gScale + 0.5)
EndProcedure

; =============================================================================
;  Capturing, one thread for each view
; =============================================================================
Procedure CaptureThread(*v.View)
  Protected *live = AllocateMemory(#W * #H * 3), result
  While gStop = #False
    result = WinCap_Grab(*v\cap, *live, 50)
    LockMutex(*v\lock)
    If result > 0
      CopyMemory(*live, *v\picture, #W * #H * 3)
      *v\have = #True
      *v\count + 1 : *v\sum + WinCap_RenderMs(*v\cap)
      If WinCap_RenderMs(*v\cap) > *v\most : *v\most = WinCap_RenderMs(*v\cap) : EndIf
    ElseIf result < 0
      *v\have = #False
    EndIf
    If (result > 0 Or result <> *v\result) And *v\posted = #False
      *v\posted = #True
      PostEvent(#NewPicture, #MainWindow, 0, 0, *v)
    EndIf
    *v\result = result
    UnlockMutex(*v\lock)
    If result < 0 : Delay(100) : EndIf     ; nothing to capture now: look again in a moment
  Wend
  FreeMemory(*live)
EndProcedure

; =============================================================================
;  The window
; =============================================================================
Procedure.i CropTooLarge()                 ; #True if the crop leaves nothing of the first window
  Protected r.RECT, w, h
  Select GetGadgetState(#Area)
    Case #WinCap_WholeWindow : GetWindowRect_(gWindow, @r)
    Case #WinCap_Child       : GetWindowRect_(Chosen(#InnerList), @r)
    Default                  : GetClientRect_(gWindow, @r)
  EndSelect
  w = r\right - r\left - Val(GetGadgetText(#CropL)) - Val(GetGadgetText(#CropR))
  h = r\bottom - r\top - Val(GetGadgetText(#CropT)) - Val(GetGadgetText(#CropB))
  ProcedureReturn Bool(w < 2 Or h < 2)
EndProcedure

Procedure DrawView(*v.View)
  Protected dc, w, h, pw, ph, bi.BITMAPINFO, t$
  dc = StartDrawing(CanvasOutput(*v\gadget))
  If dc = 0 : ProcedureReturn : EndIf
  w = OutputWidth() : h = OutputHeight()
  Box(0, 0, w, h, RGB(45, 45, 45))
  LockMutex(*v\lock)
  *v\posted = #False
  If *v\have
    pw = w : ph = w * #H / #W
    If ph > h : ph = h : pw = h * #W / #H : EndIf
    bi\bmiHeader\biSize = SizeOf(BITMAPINFOHEADER)
    bi\bmiHeader\biWidth = #W : bi\bmiHeader\biHeight = -#H : bi\bmiHeader\biPlanes = 1 : bi\bmiHeader\biBitCount = 24
    SetStretchBltMode_(dc, #HALFTONE)
    SetBrushOrgEx_(dc, 0, 0, 0)
    StretchDIBits_(dc, (w - pw) / 2, (h - ph) / 2, pw, ph, 0, 0, #W, #H, *v\picture, @bi, #DIB_RGB_COLORS, #SRCCOPY)
  Else
    Select *v\result
      Case #WinCap_Closed    : t$ = "Choose a window"
      Case #WinCap_Minimized : t$ = "The window is minimized or hidden"
      Case #WinCap_Failed
        t$ = "This can't be captured"
        If *v\gadget = #Preview1 And CropTooLarge()
          t$ = "The crop leaves nothing to show. Use smaller numbers, or click Reset crop."
        ElseIf *v\gadget = #Preview1 And GetGadgetState(#Area) = #WinCap_Child
          t$ = "That inner area is gone. Choose another, or show the contents."
        EndIf
    EndSelect
    DrawingMode(#PB_2DDrawing_Transparent)
    DrawingFont(GetGadgetFont(#PB_Default))
    DrawText((w - TextWidth(t$)) / 2, (h - TextHeight(t$)) / 2, t$, RGB(220, 220, 220))
  EndIf
  UnlockMutex(*v\lock)
  StopDrawing()
EndProcedure

Procedure ShowSpeed(*v.View, gadget, seconds.d)
  Protected count, sum.d, most.d, t$
  LockMutex(*v\lock)
  count = *v\count : sum = *v\sum : most = *v\most
  *v\count = 0 : *v\sum = 0 : *v\most = 0
  UnlockMutex(*v\lock)
  Select WinCap_Method(*v\cap)
    Case #WinCap_NewMethod    : t$ = "new method"
    Case #WinCap_BackupMethod : t$ = "backup method"
  EndSelect
  If *v\have = #False
    t$ = ""
  ElseIf count
    t$ = StrD(count / seconds, 0) + " new pictures a second, " + StrD(sum / count, 1) + " ms each, longest " + StrD(most, 1) + " ms, " + t$
  Else
    t$ = "No new pictures, because the window isn't changing (" + t$ + ")"
  EndIf
  If GetGadgetText(gadget) <> t$ : SetGadgetText(gadget, t$) : EndIf
EndProcedure

Procedure Arrange()
  Protected w = WindowWidth(#MainWindow), h = WindowHeight(#MainWindow), top = S(142), high, wide
  high = h - top - S(34)
  If high < 10 : high = 10 : EndIf
  If GetGadgetState(#SecondList) > 0
    wide = (w - S(30)) / 2
    HideGadget(#Preview2, #False) : HideGadget(#Speed2, #False)
    ResizeGadget(#Preview2, w - S(10) - wide, top, wide, high)
    ResizeGadget(#Speed2, w - S(10) - wide, h - S(26), wide, S(20))
  Else
    wide = w - S(20)
    HideGadget(#Preview2, #True) : HideGadget(#Speed2, #True)
  EndIf
  ResizeGadget(#Preview1, S(10), top, wide, high)
  ResizeGadget(#Speed1, S(10), h - S(26), wide, S(20))
  DrawView(@gView(0)) : DrawView(@gView(1))
EndProcedure

Procedure DrawPicker()
  Protected n, c
  If StartDrawing(CanvasOutput(#Picker))
    n = OutputWidth() : c = n / 2
    Box(0, 0, n, OutputHeight(), GetSysColor_(#COLOR_BTNFACE))
    If gPicking = #False
      Circle(c, c, n * 14 / 36, RGB(200, 30, 30)) : Circle(c, c, n * 11 / 36, GetSysColor_(#COLOR_BTNFACE))
      Circle(c, c, n * 5 / 36, RGB(200, 30, 30))
    EndIf
    StopDrawing()
  EndIf
EndProcedure

Procedure DrawBarColor()
  If StartDrawing(CanvasOutput(#BarColor))
    Box(0, 0, OutputWidth(), OutputHeight(), RGB(110, 110, 110))
    Box(1, 1, OutputWidth() - 2, OutputHeight() - 2, gBarColor)
    StopDrawing()
  EndIf
EndProcedure

Procedure FillWindowLists()
  Protected NewList windows.WinCap_Window(), t$, i, gadget, before.i
  WinCap_Windows(windows())
  For i = 0 To 1
    gadget = #WindowList
    If i : gadget = #SecondList : EndIf
    If GetGadgetState(gadget) >= 0 : before = GetGadgetItemData(gadget, GetGadgetState(gadget)) : Else : before = 0 : EndIf
    ClearGadgetItems(gadget)
    AddGadgetItem(gadget, -1, "(none)")
    SetGadgetState(gadget, 0)
    ForEach windows()
      t$ = windows()\title
      If Len(t$) > 70 : t$ = Left(t$, 67) + "..." : EndIf
      AddGadgetItem(gadget, -1, t$ + "   [" + windows()\program + "]")
      SetGadgetItemData(gadget, CountGadgetItems(gadget) - 1, windows()\handle)
      If windows()\handle = before : SetGadgetState(gadget, CountGadgetItems(gadget) - 1) : EndIf
    Next
  Next
EndProcedure

Procedure.i Chosen(gadget)                 ; the window that's chosen in a list, or 0
  If GetGadgetState(gadget) < 0 : ProcedureReturn 0 : EndIf
  ProcedureReturn GetGadgetItemData(gadget, GetGadgetState(gadget))
EndProcedure

Procedure FillInnerList(choose.i)
  Protected NewList children.WinCap_Window()
  WinCap_Children(Chosen(#WindowList), children())
  ClearGadgetItems(#InnerList)
  ForEach children()
    AddGadgetItem(#InnerList, -1, Str(children()\width) + " x " + Str(children()\height) + "   " + children()\class)
    SetGadgetItemData(#InnerList, CountGadgetItems(#InnerList) - 1, children()\handle)
    If children()\handle = choose Or CountGadgetItems(#InnerList) = 1
      SetGadgetState(#InnerList, CountGadgetItems(#InnerList) - 1)
    EndIf
  Next
  DisableGadget(#InnerList, Bool(GetGadgetState(#Area) <> #WinCap_Child))
EndProcedure

Procedure ApplyArea()
  DisableGadget(#InnerList, Bool(GetGadgetState(#Area) <> #WinCap_Child))
  WinCap_SetArea(gView(0)\cap, GetGadgetState(#Area), Chosen(#InnerList))
EndProcedure

Procedure ApplyCrop()
  Protected l = Val(GetGadgetText(#CropL)), t = Val(GetGadgetText(#CropT)), r = Val(GetGadgetText(#CropR)), b = Val(GetGadgetText(#CropB))
  WinCap_SetCrop(gView(0)\cap, l, t, r, b)      ; an empty box counts as 0
  DisableGadget(#ResetCrop, Bool(l = 0 And t = 0 And r = 0 And b = 0))
  If gView(0)\have = #False : DrawView(@gView(0)) : EndIf   ; the message may be about the crop
EndProcedure

Procedure ResetCrop()
  Protected i
  For i = #CropL To #CropB : SetGadgetState(i, 0) : SetGadgetText(i, "0") : Next
  ApplyCrop()
EndProcedure

; Clicking in a crop box, or coming to it with Tab, selects the number, so that typing replaces it. Otherwise a 0 typed
; after 300 makes 3000. Leaving an empty box puts a 0 in it.
Procedure.i CropBox(hwnd.i, message, wParam.i, lParam.i)
  Protected result.i = CallWindowProc_(gOldBox, hwnd, message, wParam, lParam), first.l, last.l
  Select message
    Case #WM_LBUTTONUP                     ; unless part of it was selected by dragging
      SendMessage_(hwnd, #EM_GETSEL, @first, @last)
      If first = last : SendMessage_(hwnd, #EM_SETSEL, 0, -1) : EndIf
    Case #WM_SETFOCUS
      SendMessage_(hwnd, #EM_SETSEL, 0, -1)
    Case #WM_KILLFOCUS
      If GetWindowTextLength_(hwnd) = 0 : SetWindowText_(hwnd, "0") : EndIf
  EndSelect
  ProcedureReturn result
EndProcedure

Procedure ApplyWindow(inner.i = 0)
  If Chosen(#WindowList) <> gWindow        ; a crop made for one window rarely suits another
    gWindow = Chosen(#WindowList)
    ResetCrop()
  EndIf
  FillInnerList(inner)
  WinCap_SetWindow(gView(0)\cap, gWindow)
  ApplyArea()
EndProcedure

; Dragging the target onto a window chooses it. With Shift, just the inner area under the pointer.
Procedure PickWindow()
  Protected hwnd.i = WinCap_WindowAtPointer(), inner.i, i
  If hwnd = 0 : ProcedureReturn : EndIf
  If GetAsyncKeyState_(#VK_SHIFT) & $8000 : inner = WinCap_ChildAtPointer(hwnd) : EndIf
  FillWindowLists()
  For i = 0 To CountGadgetItems(#WindowList) - 1
    If GetGadgetItemData(#WindowList, i) = hwnd : SetGadgetState(#WindowList, i) : EndIf
  Next
  If Chosen(#WindowList) <> hwnd : ProcedureReturn : EndIf
  If inner
    SetGadgetState(#Area, #WinCap_Child)
  ElseIf GetGadgetState(#Area) = #WinCap_Child
    SetGadgetState(#Area, #WinCap_Contents)
  EndIf
  ApplyWindow(inner)
EndProcedure

Procedure SavePicture()
  Protected file$, *copy, have, image, y
  *copy = AllocateMemory(#W * #H * 3)
  LockMutex(gView(0)\lock)                 ; the picture as it is now, not when the file name has been typed
  have = gView(0)\have
  CopyMemory(gView(0)\picture, *copy, #W * #H * 3)
  UnlockMutex(gView(0)\lock)
  If have = #False
    MessageRequester("WindowCapture", "There's no picture to save yet.")
  Else
    file$ = SaveFileRequester("Save picture", GetUserDirectory(#PB_Directory_Pictures) + "Window.png", "PNG picture (*.png)|*.png", 0)
    If file$ <> ""
      If LCase(GetExtensionPart(file$)) <> "png" : file$ + ".png" : EndIf
      image = CreateImage(#PB_Any, #W, #H, 24)
      If image And StartDrawing(ImageOutput(image))
        For y = 0 To #H - 1                ; an image of 24 bits has its last line first
          CopyMemory(*copy + (#H - 1 - y) * #W * 3, DrawingBuffer() + y * DrawingBufferPitch(), #W * 3)
        Next
        StopDrawing()
        If SaveImage(image, file$, #PB_ImagePlugin_PNG) = 0
          MessageRequester("WindowCapture", "Couldn't save " + file$, #PB_MessageRequester_Error)
        EndIf
        FreeImage(image)
      EndIf
    EndIf
  EndIf
  FreeMemory(*copy)
EndProcedure

Procedure MeasureLetters()
  Protected dc = GetDC_(0), old, tm.TEXTMETRIC
  old = SelectObject_(dc, GetGadgetFont(#PB_Default))
  GetTextMetrics_(dc, @tm)
  SelectObject_(dc, old)
  ReleaseDC_(0, dc)
  gScale = tm\tmHeight / DesktopResolutionY() / 16.0
  If gScale < 1 : gScale = 1 : ElseIf gScale > 3 : gScale = 3 : EndIf
EndProcedure

Define i, event, quit, color, inner.i, since.q, now.q

MeasureLetters()
If OpenWindow(#MainWindow, 0, 0, S(820), S(620), "WindowCapture test", #PB_Window_SystemMenu | #PB_Window_MinimizeGadget | #PB_Window_MaximizeGadget | #PB_Window_SizeGadget | #PB_Window_ScreenCentered | #PB_Window_Invisible) = 0
  End 1
EndIf
WindowBounds(#MainWindow, S(820), S(360), #PB_Ignore, #PB_Ignore)

TextGadget(#WindowLabel, S(10), S(14), S(60), S(20), "Window:")
ComboBoxGadget(#WindowList, S(70), S(10), S(510), S(24))
CanvasGadget(#Picker, S(586), S(6), S(32), S(32))
GadgetToolTip(#Picker, "Drag this onto any window to choose it. Hold Shift as you let go to take just the inner area there.")
ButtonGadget(#Refresh, S(626), S(9), S(80), S(26), "Refresh")
ButtonGadget(#Save, S(710), S(9), S(100), S(26), "Save picture")

TextGadget(#AreaLabel, S(10), S(48), S(60), S(20), "Show:")
ComboBoxGadget(#Area, S(70), S(44), S(130), S(24))
AddGadgetItem(#Area, -1, "Contents") : AddGadgetItem(#Area, -1, "Whole window") : AddGadgetItem(#Area, -1, "Inner area")
SetGadgetState(#Area, 0)
ComboBoxGadget(#InnerList, S(206), S(44), S(374), S(24))
TextGadget(#MethodLabel, S(590), S(48), S(60), S(20), "Method:")
ComboBoxGadget(#Method, S(650), S(44), S(160), S(24))
AddGadgetItem(#Method, -1, "Automatic") : AddGadgetItem(#Method, -1, "New") : AddGadgetItem(#Method, -1, "Backup")
SetGadgetState(#Method, 0)

TextGadget(#CropLabel, S(10), S(82), S(152), S(20), "Crop left, top, right, bottom:")
SpinGadget(#CropL, S(164), S(78), S(54), S(24), 0, 9999, #PB_Spin_Numeric)
SpinGadget(#CropT, S(220), S(78), S(54), S(24), 0, 9999, #PB_Spin_Numeric)
SpinGadget(#CropR, S(276), S(78), S(54), S(24), 0, 9999, #PB_Spin_Numeric)
SpinGadget(#CropB, S(332), S(78), S(54), S(24), 0, 9999, #PB_Spin_Numeric)
For i = #CropL To #CropB
  SetGadgetState(i, 0)
  gOldBox = SetWindowLongPtr_(GadgetID(i), #GWLP_WNDPROC, @CropBox())
Next
ButtonGadget(#ResetCrop, S(392), S(77), S(88), S(26), "Reset crop")
DisableGadget(#ResetCrop, #True)
TextGadget(#FitLabel, S(492), S(82), S(30), S(20), "Fit:")
ComboBoxGadget(#Fit, S(516), S(78), S(134), S(24))
AddGadgetItem(#Fit, -1, "With bars") : AddGadgetItem(#Fit, -1, "Fill and trim") : AddGadgetItem(#Fit, -1, "Stretch")
SetGadgetState(#Fit, 0)
CanvasGadget(#BarColor, S(656), S(78), S(24), S(24))
GadgetToolTip(#BarColor, "The color of the bars. Click to change it.")
CheckBoxGadget(#Pointer, S(690), S(80), S(120), S(20), "Mouse pointer")

TextGadget(#SecondLabel, S(10), S(116), S(120), S(20), "Second window:")
ComboBoxGadget(#SecondList, S(130), S(112), S(450), S(24))
CanvasGadget(#Preview1, S(10), S(142), S(800), S(444))
CanvasGadget(#Preview2, S(10), S(142), S(100), S(100))
TextGadget(#Speed1, S(10), S(594), S(800), S(20), "")
TextGadget(#Speed2, S(10), S(594), S(100), S(20), "")

For i = 0 To 1
  gView(i)\cap     = WinCap_Open(0, #W, #H)
  gView(i)\lock    = CreateMutex()
  gView(i)\picture = AllocateMemory(#W * #H * 3)
  gView(i)\result  = #WinCap_Closed
  gView(i)\gadget  = #Preview1 + i
Next

FillWindowLists()
If CountGadgetItems(#WindowList) > 1 : SetGadgetState(#WindowList, 1) : EndIf   ; the one in front, to start with
ApplyWindow()
DrawPicker() : DrawBarColor() : Arrange()
BindEvent(#PB_Event_SizeWindow, @Arrange(), #MainWindow)
AddWindowTimer(#MainWindow, 1, 1000)
since = ElapsedMilliseconds()
For i = 0 To 1
  gView(i)\thread = CreateThread(@CaptureThread(), @gView(i))
Next
HideWindow(#MainWindow, #False)

Repeat
  event = WaitWindowEvent()
  Select event
    Case #NewPicture
      DrawView(EventData())

    Case #PB_Event_Timer
      now = ElapsedMilliseconds()
      If now > since
        ShowSpeed(@gView(0), #Speed1, (now - since) / 1000.0)
        ShowSpeed(@gView(1), #Speed2, (now - since) / 1000.0)
      EndIf
      since = now

    Case #PB_Event_Gadget
      Select EventGadget()
        Case #WindowList
          If EventType() = #PB_EventType_Change : ApplyWindow() : EndIf
        Case #SecondList
          If EventType() = #PB_EventType_Change
            WinCap_SetWindow(gView(1)\cap, Chosen(#SecondList))
            Arrange()
          EndIf
        Case #Refresh
          inner = Chosen(#InnerList)       ; keep it, if it's still there
          FillWindowLists()
          ApplyWindow(inner)
          WinCap_SetWindow(gView(1)\cap, Chosen(#SecondList))
          Arrange()
        Case #Area, #InnerList
          If EventType() = #PB_EventType_Change : ApplyArea() : EndIf
        Case #Fit
          WinCap_SetFit(gView(0)\cap, GetGadgetState(#Fit))
        Case #Method
          WinCap_SetMethod(gView(0)\cap, GetGadgetState(#Method))
        Case #Pointer
          WinCap_SetPointer(gView(0)\cap, GetGadgetState(#Pointer))
        Case #CropL, #CropT, #CropR, #CropB
          ApplyCrop()
        Case #ResetCrop
          ResetCrop()
        Case #BarColor
          If EventType() = #PB_EventType_LeftClick
            color = ColorRequester(gBarColor, WindowID(#MainWindow))
            If color <> -1
              gBarColor = color
              WinCap_SetBarColor(gView(0)\cap, gBarColor)
              DrawBarColor()
            EndIf
          EndIf
        Case #Save
          SavePicture()
        Case #Picker
          Select EventType()
            Case #PB_EventType_LeftButtonDown
              gPicking = #True
              DrawPicker()
              SetGadgetAttribute(#Picker, #PB_Canvas_Cursor, #PB_Cursor_Cross)
            Case #PB_EventType_LeftButtonUp
              If gPicking
                gPicking = #False
                SetGadgetAttribute(#Picker, #PB_Canvas_Cursor, #PB_Cursor_Default)
                DrawPicker()
                PickWindow()
              EndIf
          EndSelect
      EndSelect

    Case #PB_Event_CloseWindow
      quit = #True
  EndSelect
Until quit

gStop = #True                              ; first the threads, then what they use
For i = 0 To 1
  WaitThread(gView(i)\thread)
  WinCap_Close(gView(i)\cap)
Next
End

; IDE Options = PureBasic 6.41 (Windows - x64)
; EnableThread
; EnableXP
; DPIAware
; Optimizer
; Executable = Executables\WindowCaptureTest.exe
