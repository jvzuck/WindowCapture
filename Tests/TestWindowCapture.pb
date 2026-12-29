; =============================================================================
;  TestWindowCapture  -  checks WindowCapture.pbi with made-up windows
;
;  Compares every pixel with PptCapture.pbi, the older code it was made from (which was itself checked against a C++
;  version), and with the screen. Compile as a Console program. Shows a few windows and closes them by itself.
;  Don't put other windows on top, while it runs: about 2 minutes.
; =============================================================================
EnableExplicit
XIncludeFile "..\WindowCapture.pbi"
XIncludeFile "PptCapture.pbi"

#W = 1280
#H = 720
#Room = 60000000                           ; bytes, enough for any size used here
#Guard = $5A                               ; bytes after a picture, that must stay as they are

Enumeration 1                              ; what the test thread can ask the main thread to do
  #AskResize
  #AskCover
  #AskUncover
  #AskReset
  #AskMinimize
  #AskRestore
  #AskHide
  #AskShow
  #AskClose
  #AskToPointer
  #AskTop
  #AskNotTop
EndEnumeration

Structure Worker
  hwnd.i
  thread.i
  cap.i
  mark.l                                   ; the color of this window's top left corner
  count.l
  wrong.l
  most.d
  stop.l
  result.l
  dpiSame.l
  comFree.l
  sta.l
  *picture
EndStructure

Prototype.i GetDpiProto()
Global getDpi.GetDpiProto
Global gHwnd, gPane, gOther, gFinished, gMoving, gAsk, gAnswered, gWin, gNewW, gNewH, gFails
Global *a = AllocateMemory(#Room), *b = AllocateMemory(#Room), *c = AllocateMemory(#Room)

Procedure Say(text$)
  PrintN(text$)
  WriteStringN(0, text$)
  FlushFileBuffers(0)
EndProcedure

Procedure Check(ok, text$)
  If ok
    Say("  ok    " + text$)
  Else
    Say("  WRONG " + text$)
    gFails + 1
  EndIf
  ProcedureReturn ok
EndProcedure

Procedure Ask(what, win = 0, w = 0, h = 0, wait = 500)
  gWin = win : gNewW = w : gNewH = h
  gAnswered = #False
  gAsk = what
  While gAnswered = #False : Delay(1) : Wend
  Delay(wait)
EndProcedure

Procedure.s Compare(*p.Ascii, *q.Ascii, size, *most.Integer)
  Protected i, d, most, sum.q, count
  For i = 1 To size
    If *p\a <> *q\a
      d = Abs(*p\a - *q\a)
      If d > most : most = d : EndIf
      count + 1 : sum + d
    EndIf
    *p + 1 : *q + 1
  Next
  *most\i = most
  ProcedureReturn "values that differ " + Str(count) + ", biggest difference " + Str(most) + ", average " + StrD(sum / (1.0 * size), 3)
EndProcedure

Procedure PixelAt(*picture, w, x, y)
  Protected *p.Ascii = *picture + (y * w + x) * 3
  ProcedureReturn RGB(PeekA(*p + 2), PeekA(*p + 1), PeekA(*p))
EndProcedure

; Two pictures of a whole window or its contents, without the parts Windows makes see-through: the thin line around the
; window and its rounded corners. The new method leaves those dark, and other ways show what is behind them.
Procedure.s CompareInside(*p, *q, w, h, edge, *wrong.Integer)
  Protected x, y, wrong, all
  For y = edge To h - 1 - edge
    For x = edge To w - 1 - edge
      If (x < 20 Or x >= w - 20) And (y < 20 Or y >= h - 20) : Continue : EndIf
      all + 1
      If PixelAt(*p, w, x, y) <> PixelAt(*q, w, x, y) : wrong + 1 : EndIf
    Next
  Next
  *wrong\i = wrong
  ProcedureReturn "pixels that differ " + Str(wrong) + " of " + Str(all) + ", without the corners" + Mid(" and the window's thin edge", 1 + 100 * Bool(edge = 0))
EndProcedure

; Asks until there's a picture. PptCapture and WindowCapture both give 1 for that.
Procedure PptUntil(hwnd, pane, aspect.d, *out, w = #W, h = #H)
  Protected i, r
  For i = 1 To 60
    r = pcGrab(hwnd, pane, 0, aspect, w, h, *out, 50)
    If r > 0 : Break : EndIf
  Next
  ProcedureReturn r
EndProcedure

Procedure FirstPicture(*cap, *out)
  Protected i, r
  For i = 1 To 60
    r = WinCap_Grab(*cap, *out, 50)
    If r > 0 : Break : EndIf
  Next
  ProcedureReturn r
EndProcedure

; Takes everything there is, until the window has given nothing new for a while
Procedure Settle(*cap, *out)
  Protected i, quiet, count
  For i = 1 To 200
    If WinCap_Grab(*cap, *out, 20) = #WinCap_NothingNew : quiet + 1 : Else : quiet = 0 : count + 1 : EndIf
    If quiet >= 20 : Break : EndIf
  Next
  ProcedureReturn count
EndProcedure

; Compares with PptCapture. That one blends a little of what's next to the captured part into the outermost line, such as
; the title bar. WindowCapture doesn't, so that one line around the window's picture may differ, and nothing else.
Procedure.s ComparePpt(*cap.WinCapP_Capture, *p, *q, *wrong.Integer)
  Protected x, y, edge, wrong, s.RECT, d.RECT, old = WinCapP_RealPixels()
  WinCapP_Source(*cap\now, 0, 0, @s)
  WinCapP_OldPixels(old)
  WinCapP_Target(*cap\now, @s, @d)
  For y = 0 To #H - 1
    For x = 0 To #W - 1
      If PixelAt(*p, #W, x, y) <> PixelAt(*q, #W, x, y)
        If ((x = d\left Or x = d\right - 1) And y >= d\top And y < d\bottom) Or ((y = d\top Or y = d\bottom - 1) And x >= d\left And x < d\right)
          edge + 1
        Else
          wrong + 1
        EndIf
      EndIf
    Next
  Next
  *wrong\i = wrong
  ProcedureReturn "pixels that differ " + Str(wrong) + ", and in the outermost line " + Str(edge)
EndProcedure

Procedure SamePpt(name$, area, child, fit, aspect.d)
  Protected *cap = WinCap_Open(gHwnd, #W, #H), r1, r2, most, t$
  WinCap_SetArea(*cap, area, child)
  WinCap_SetFit(*cap, fit)
  pcStop()
  r1 = PptUntil(gHwnd, child, aspect, *a)
  r2 = FirstPicture(*cap, *b)
  t$ = ComparePpt(*cap, *a, *b, @most)
  Check(Bool(r1 = 1 And r2 = 1 And most = 0 And pcMethod() = 1 And WinCap_Method(*cap) = #WinCap_NewMethod), name$ + ": " + t$)
  WinCap_Close(*cap)
EndProcedure

; The size of a window's contents, and of the whole window, in real pixels
Procedure ClientSize(hwnd, *w.Integer, *h.Integer)
  Protected r.RECT, old = WinCapP_RealPixels()
  GetClientRect_(hwnd, @r)
  WinCapP_OldPixels(old)
  *w\i = r\right : *h\i = r\bottom
EndProcedure

Procedure Resizes(name$, sizes$, wait)
  Protected *cap.WinCapP_Capture, i, r1, came, extra, starts, most, t$, stopAt.q
  Ask(#AskReset)
  *cap = WinCap_Open(gHwnd, #W, #H)
  FirstPicture(*cap, *b)
  For i = 1 To CountString(sizes$, ",") + 1
    t$ = StringField(sizes$, i, ",")
    Ask(#AskResize, 0, Val(StringField(t$, 1, "x")), Val(StringField(t$, 2, "x")), 0)
    stopAt = ElapsedMilliseconds() + wait
    While ElapsedMilliseconds() < stopAt
      If WinCap_Grab(*cap, *b, 20) > 0 : came + 1 : EndIf
    Wend
  Next
  For i = 1 To 2
    starts = *cap\starts
    stopAt = ElapsedMilliseconds() + 1200
    While ElapsedMilliseconds() < stopAt
      If WinCap_Grab(*cap, *b, 20) > 0
        If i = 1 : came + 1 : Else : extra + 1 : EndIf
      EndIf
    Wend
  Next
  starts = *cap\starts - starts            ; it must not keep starting again. Windows may well give more pictures itself.
  pcStop()
  r1 = PptUntil(gHwnd, 0, 0, *a)
  t$ = ComparePpt(*cap, *a, *b, @most)
  Check(Bool(r1 = 1 And came > 0 And starts = 0 And most = 0), name$ + ": " + Str(came) + " new, then " + Str(extra) + " with " + Str(starts) + " more starts, " + t$)
  WinCap_Close(*cap)
EndProcedure

; After a change on a still window: a picture at once, the same as from a new capture with these settings
Procedure Redraw(name$, *cap, *fresh)
  Protected r1 = WinCap_Grab(*cap, *a, 0), r2 = FirstPicture(*fresh, *b), r3, most, t$
  r3 = WinCap_Grab(*cap, *c, 0)
  t$ = Compare(*a, *b, #W * #H * 3, @most)
  Check(Bool(r1 = 1 And r2 = 1 And r3 = 0 And most = 0), name$ + ": result " + Str(r1) + ", then " + Str(r3) + ", against a new capture: " + t$)
  WinCap_Close(*fresh)
EndProcedure

Procedure.q Handles()
  Protected n.l, lib = OpenLibrary(#PB_Any, "kernel32.dll")
  If lib
    CallFunction(lib, "GetProcessHandleCount", GetCurrentProcess_(), @n)
    CloseLibrary(lib)
  EndIf
  ProcedureReturn n
EndProcedure

Procedure.q Memory()
  Protected pm.PROCESS_MEMORY_COUNTERS
  GetProcessMemoryInfo_(GetCurrentProcess_(), @pm, SizeOf(PROCESS_MEMORY_COUNTERS))
  ProcedureReturn pm\PagefileUsage
EndProcedure

Procedure Speed(name$, method)             ; method 0 = PptCapture
  Protected *cap, start.q, t1.q, t2.q, freq.q, r, count, sum.d, most.d, ms.d
  QueryPerformanceFrequency_(@freq)
  If method
    *cap = WinCap_Open(gHwnd, #W, #H)
    WinCap_SetMethod(*cap, method)
    FirstPicture(*cap, *b)
  Else
    pcStop() : PptUntil(gHwnd, 0, 0, *b)
  EndIf
  start = ElapsedMilliseconds()
  Repeat
    QueryPerformanceCounter_(@t1)
    If method : r = WinCap_Grab(*cap, *b, 0) : Else : r = pcGrab(gHwnd, 0, 0, 0, #W, #H, *b, 0) : EndIf
    QueryPerformanceCounter_(@t2)
    If r > 0
      ms = (t2 - t1) * 1000.0 / freq
      count + 1 : sum + ms
      If ms > most : most = ms : EndIf
    EndIf
    Delay(10)
  Until ElapsedMilliseconds() - start > 5000
  If count = 0 : count = 1 : EndIf
  Say("        " + name$ + ": " + StrD(count / 5.0, 1) + " new pictures a second, " + StrD(sum / count, 2) + " ms each, longest " + StrD(most, 2) + " ms")
  WinCap_Close(*cap)
EndProcedure

; Keeps capturing one window, and checks in every picture that it's the right window
Procedure Keep(*w.Worker)
  Protected *cap = WinCap_Open(*w\hwnd, #W, #H), *picture = AllocateMemory(#W * #H * 3)
  WinCap_SetFit(*cap, #WinCap_Stretch)
  While *w\stop = #False
    If WinCap_Grab(*cap, *picture, 50) > 0
      *w\count + 1
      If PixelAt(*picture, #W, 3, 3) <> *w\mark : *w\wrong + 1 : EndIf
      If WinCap_RenderMs(*cap) > *w\most : *w\most = WinCap_RenderMs(*cap) : EndIf
    EndIf
  Wend
  WinCap_Close(*cap)
  FreeMemory(*picture)
EndProcedure

; One capture in a new thread, which must be left as it was
Procedure Once(*w.Worker)
  Protected *cap = *w\cap, dpi, *picture = AllocateMemory(#W * #H * 3)
  If *w\sta : CoInitializeEx_(0, 2) : EndIf
  dpi = getDpi()
  If *cap = 0
    *cap = WinCap_Open(*w\hwnd, #W, #H)
  Else
    WinCap_SetBarColor(*cap, 0)            ; so there's a new picture, although the window is still
  EndIf
  WinCap_SetFit(*cap, #WinCap_Stretch)
  *w\result = FirstPicture(*cap, *picture)
  If PixelAt(*picture, #W, 3, 3) <> *w\mark : *w\wrong + 1 : EndIf
  *w\dpiSame = Bool(getDpi() = dpi)
  If *w\cap = 0 : WinCap_Close(*cap) : EndIf
  If *w\sta
    CoUninitialize_()
  Else
    *w\comFree = Bool(CoInitializeEx_(0, 2) = 0)   ; would refuse if the thread's COM had been set up
    If *w\comFree : CoUninitialize_() : EndIf
  EndIf
  FreeMemory(*picture)
EndProcedure

Procedure Tests(*unused)
  Protected *cap, *cap2, *fresh, most, r1, r2, r3, t$, i, x, y, w, h, cw, ch, n, good, bad, before.q, memory.q, mid.q
  Protected r.RECT, old, dc, screen, bmp, *bits, bi.BITMAPINFO, w1.Worker, w2.Worker, program, title$, ci.CURSORINFO, pt1.POINT, pt2.POINT
  Protected color, edge.l
  Protected NewList found.WinCap_Window()
  Delay(1000)

  Say("Compared with PptCapture.pbi, pixel by pixel")
  SamePpt("contents", #WinCap_Contents, 0, #WinCap_Fit, 0)
  SamePpt("an inner area", #WinCap_Child, gPane, #WinCap_Fit, 0)
  SamePpt("fill, contents", #WinCap_Contents, 0, #WinCap_Fill, 16.0 / 9.0)
  SamePpt("fill, an inner area", #WinCap_Child, gPane, #WinCap_Fill, 16.0 / 9.0)
  Ask(#AskCover)
  SamePpt("covered by another window", #WinCap_Contents, 0, #WinCap_Fit, 0)
  Ask(#AskUncover)
  Ask(#AskResize, 0, 1250, 400)
  SamePpt("wide, bars above and below", #WinCap_Contents, 0, #WinCap_Fit, 0)
  SamePpt("wide, filled", #WinCap_Contents, 0, #WinCap_Fill, 16.0 / 9.0)
  Ask(#AskResize, 0, 500, 760)
  SamePpt("tall, bars at the sides", #WinCap_Contents, 0, #WinCap_Fit, 0)
  SamePpt("tall, filled", #WinCap_Contents, 0, #WinCap_Fill, 16.0 / 9.0)
  Ask(#AskReset)

  Say("The whole window, compared with the screen")
  Ask(#AskTop)
  WinCapP_Load()
  old = WinCapP_RealPixels()
  WinCapP_FrameRect(gHwnd, @r)
  w = r\right - r\left : h = r\bottom - r\top
  WinCapP_DwmGet(gHwnd, 37, @edge, 4)     ; how thick Windows draws the line around the window
  bi\bmiHeader\biSize = SizeOf(BITMAPINFOHEADER)
  bi\bmiHeader\biWidth = w : bi\bmiHeader\biHeight = -h : bi\bmiHeader\biPlanes = 1 : bi\bmiHeader\biBitCount = 32
  screen = GetDC_(0) : dc = CreateCompatibleDC_(screen)
  bmp = CreateDIBSection_(dc, @bi, 0, @*bits, 0, 0)
  SelectObject_(dc, bmp)
  BitBlt_(dc, 0, 0, w, h, screen, r\left, r\top, #SRCCOPY)
  GdiFlush_()
  For i = 0 To w * h - 1 : WinCapP_PackRow(*bits + i * 4, *a + i * 3, 1) : Next
  DeleteDC_(dc) : DeleteObject_(bmp) : ReleaseDC_(0, screen)
  WinCapP_OldPixels(old)
  *cap = WinCap_Open(gHwnd, w, h)
  WinCap_SetArea(*cap, #WinCap_WholeWindow)
  r1 = FirstPicture(*cap, *b)
  t$ = CompareInside(*a, *b, w, h, edge, @bad)
  Check(Bool(r1 = 1 And bad = 0 And edge < 5), Str(w) + " x " + Str(h) + ", edge " + Str(edge) + ": " + t$)
  WinCap_SetMethod(*cap, #WinCap_BackupMethod)
  r1 = FirstPicture(*cap, *b)
  Say("        with the backup method, result " + Str(r1) + ": " + CompareInside(*a, *b, w, h, edge, @bad))
  WinCap_Close(*cap)
  Ask(#AskNotTop)

  Say("Crop")
  ClientSize(gHwnd, @cw, @ch)
  *cap = WinCap_Open(gHwnd, cw, ch)
  FirstPicture(*cap, *a)
  w = cw - 80 : h = ch - 90
  WinCap_SetCrop(*cap, 30, 20, 50, 70)
  WinCap_SetSize(*cap, w, h)
  FillMemory(*b + w * h * 3, 1000, #Guard)
  r1 = WinCap_Grab(*cap, *b, 0)
  bad = 0
  For y = 0 To h - 1
    If CompareMemory(*a + ((y + 20) * cw + 30) * 3, *b + y * w * 3, w * 3) = 0 : bad + 1 : EndIf
  Next
  Check(Bool(r1 = 1 And bad = 0), "left 30, top 20, right 50, bottom 70: lines that differ from the uncropped picture: " + Str(bad) + " of " + Str(h))
  good = #True
  For i = 0 To 999
    If PeekA(*b + w * h * 3 + i) <> #Guard : good = #False : EndIf
  Next
  Check(good, "nothing is written past the end of the picture (" + Str(w) + " x " + Str(h) + ")")
  WinCap_SetCrop(*cap, cw, 0, 0, 0)
  r1 = WinCap_Grab(*cap, *b, 50) : r2 = WinCap_Grab(*cap, *b, 50)
  WinCap_SetCrop(*cap, 0, 0, 0, 0)
  r3 = WinCap_Grab(*cap, *b, 0)
  Check(Bool(r1 = -1 And r2 = -1 And r3 = 1), "a crop that leaves nothing: " + Str(r1) + ", " + Str(r2) + ", and without it " + Str(r3))
  WinCap_Close(*cap)

  Say("Fit, stretch and bar color, with a window of four colors")
  *cap = WinCap_Open(gOther, #W, #H)
  r1 = FirstPicture(*cap, *a)
  WinCap_SetBarColor(*cap, RGB(10, 200, 90))
  r2 = WinCap_Grab(*cap, *b, 0)
  bad = 0 : n = 0
  For y = 0 To #H - 1
    For x = 0 To #W - 1
      If PixelAt(*b, #W, x, y) = RGB(10, 200, 90)
        n + 1
        If PixelAt(*a, #W, x, y) <> 0 : bad + 1 : EndIf
      ElseIf PixelAt(*a, #W, x, y) <> PixelAt(*b, #W, x, y)
        bad + 1
      EndIf
    Next
  Next
  Check(Bool(r1 = 1 And r2 = 1 And bad = 0 And n > #W * 20 And n % #W = 0), "bars in a color: " + Str(n / #W) + " lines of bar, wrong pixels " + Str(bad))
  WinCap_SetFit(*cap, #WinCap_Stretch)
  r1 = WinCap_Grab(*cap, *b, 0)
  bad = 0
  For y = 0 To #H - 1
    For x = 0 To #W - 1
      If Abs(x - #W / 2) < 80 Or Abs(y - #H / 2) < 80 : Continue : EndIf   ; the circle, and blending in the middle
      If (x < 20 Or x >= #W - 20) And y >= #H - 20 : Continue : EndIf             ; the window's rounded corners
      If x < #W / 2
        If y < #H / 2 : color = RGB(0, 0, 200) : Else : color = RGB(200, 200, 0) : EndIf
      Else
        If y < #H / 2 : color = RGB(200, 0, 0) : Else : color = RGB(255, 255, 255) : EndIf
      EndIf
      If PixelAt(*b, #W, x, y) <> color : bad + 1 : EndIf
    Next
  Next
  Check(Bool(r1 = 1 And bad = 0), "stretched to every edge: wrong pixels " + Str(bad))
  WinCap_Close(*cap)

  Say("Settings changed while the window is still")
  *cap = WinCap_Open(gHwnd, #W, #H)
  FirstPicture(*cap, *a) : Settle(*cap, *a)
  WinCap_SetCrop(*cap, 100, 50, 0, 0)
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetCrop(*fresh, 100, 50, 0, 0)
  Redraw("crop", *cap, *fresh)
  WinCap_SetFit(*cap, #WinCap_Fill)
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetCrop(*fresh, 100, 50, 0, 0) : WinCap_SetFit(*fresh, #WinCap_Fill)
  Redraw("fill", *cap, *fresh)
  WinCap_SetCrop(*cap, 0, 0, 0, 0) : WinCap_SetFit(*cap, #WinCap_Stretch)
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetFit(*fresh, #WinCap_Stretch)
  Redraw("two settings at once", *cap, *fresh)
  WinCap_SetFit(*cap, #WinCap_Fit) : WinCap_SetBarColor(*cap, RGB(1, 2, 250))
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetBarColor(*fresh, RGB(1, 2, 250))
  Redraw("bar color", *cap, *fresh)
  WinCap_SetArea(*cap, #WinCap_WholeWindow)
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetBarColor(*fresh, RGB(1, 2, 250)) : WinCap_SetArea(*fresh, #WinCap_WholeWindow)
  Redraw("whole window", *cap, *fresh)
  WinCap_SetArea(*cap, #WinCap_Child, gPane)
  *fresh = WinCap_Open(gHwnd, #W, #H) : WinCap_SetBarColor(*fresh, RGB(1, 2, 250)) : WinCap_SetArea(*fresh, #WinCap_Child, gPane)
  Redraw("an inner area", *cap, *fresh)
  WinCap_SetArea(*cap, #WinCap_Child, gOther)
  r1 = WinCap_Grab(*cap, *a, 0)
  WinCap_SetArea(*cap, #WinCap_Contents)
  r2 = WinCap_Grab(*cap, *a, 0)
  Check(Bool(r1 = -1 And r2 = 1), "an inner area that isn't in this window: " + Str(r1) + ", then contents again: " + Str(r2))
  WinCap_SetWindow(*cap, gOther) : WinCap_SetBarColor(*cap, 0)
  r1 = FirstPicture(*cap, *a)
  *fresh = WinCap_Open(gOther, #W, #H) : r2 = FirstPicture(*fresh, *b)
  t$ = Compare(*a, *b, #W * #H * 3, @most)
  Check(Bool(r1 = 1 And r2 = 1 And most = 0), "another window: " + t$)
  WinCap_Close(*fresh) : WinCap_Close(*cap)

  Say("New sizes while the window is still, compared with a fresh start of PptCapture")
  Resizes("made smaller once", "900x600", 0)
  Resizes("made larger once", "1300x800", 0)
  Resizes("many sizes quickly, ending smaller", "1000x700,1250x780,800x560,1100x650,700x500,1200x700,850x620", 60)
  Resizes("many sizes quickly, ending larger", "700x500,1100x650,800x560,1250x780,900x600,1300x800", 60)
  Resizes("sizes 300 ms apart, as restarts are due", "1000x700,1250x780,800x560,1100x650", 300)
  Resizes("away and back to the same size", "900x600,1200x760", 60)
  Ask(#AskReset)

  Say("Minimized, hidden and closed")
  For i = 1 To 2
    *cap = WinCap_Open(gHwnd, #W, #H)
    If i = 2 : WinCap_SetMethod(*cap, #WinCap_BackupMethod) : t$ = "backup method" : Else : t$ = "new method" : EndIf
    FirstPicture(*cap, *a) : Settle(*cap, *a)
    If i = 2 : FirstPicture(*cap, *a) : EndIf
    Ask(#AskMinimize, 0, 0, 0, 800)
    r1 = WinCap_Grab(*cap, *b, 50)
    Ask(#AskRestore, 0, 0, 0, 800)
    r2 = FirstPicture(*cap, *b)
    If i = 1 : Settle(*cap, *b) : EndIf    ; Windows fades a window in, so compare the last picture
    Compare(*a, *b, #W * #H * 3, @most)
    Check(Bool(r1 = -2 And r2 = 1 And most = 0), t$ + ": minimized " + Str(r1) + ", restored " + Str(r2) + ", biggest difference from before " + Str(most))
    Ask(#AskHide)
    r1 = WinCap_Grab(*cap, *b, 50)
    Ask(#AskShow, 0, 0, 0, 800)
    r2 = FirstPicture(*cap, *b)
    If i = 1 : Settle(*cap, *b) : EndIf    ; Windows fades a window in, so compare the last picture
    Compare(*a, *b, #W * #H * 3, @most)
    Check(Bool(r1 = -2 And r2 = 1 And most = 0), t$ + ": hidden " + Str(r1) + ", shown " + Str(r2) + ", biggest difference from before " + Str(most))
    WinCap_Close(*cap)
  Next

  Say("The new method against the backup method")
  ClientSize(gHwnd, @cw, @ch)
  *cap = WinCap_Open(gHwnd, cw, ch) : *cap2 = WinCap_Open(gHwnd, cw, ch)
  WinCap_SetMethod(*cap2, #WinCap_BackupMethod)
  r1 = FirstPicture(*cap, *a) : r2 = FirstPicture(*cap2, *b)
  t$ = CompareInside(*a, *b, cw, ch, 0, @most)
  Check(Bool(r1 = 1 And r2 = 1 And most = 0 And WinCap_Method(*cap2) = #WinCap_BackupMethod), "at the window's own size (" + Str(cw) + " x " + Str(ch) + "): " + t$)
  WinCap_SetCrop(*cap, 30, 20, 51, 70) : WinCap_SetCrop(*cap2, 30, 20, 51, 70)
  WinCap_SetSize(*cap, cw - 81, ch - 90) : WinCap_SetSize(*cap2, cw - 81, ch - 90)
  r1 = FirstPicture(*cap, *a) : r2 = FirstPicture(*cap2, *b)
  t$ = Compare(*a, *b, (cw - 81) * (ch - 90) * 3, @most)
  Check(Bool(r1 = 1 And r2 = 1 And most = 0), "cropped, at an odd width (" + Str(cw - 81) + "): " + t$)
  WinCap_SetCrop(*cap, 0, 0, 0, 0) : WinCap_SetCrop(*cap2, 0, 0, 0, 0)
  WinCap_SetSize(*cap, #W, #H) : WinCap_SetSize(*cap2, #W, #H)
  r1 = FirstPicture(*cap, *a) : r2 = FirstPicture(*cap2, *b)
  Say("        made to fit " + Str(#W) + " x " + Str(#H) + ", where they average pixels differently: " + Compare(*a, *b, #W * #H * 3, @most))
  Protected win.PcWindow
  win\hwnd = gHwnd
  old = WinCapP_RealPixels() : pcGrabBackup(@win, #W, #H, *a) : WinCapP_OldPixels(old)
  t$ = Compare(*a, *b, #W * #H * 3, @most)
  Check(Bool(most = 0), "the backup method against PptCapture's: " + t$)
  WinCap_Close(*cap) : WinCap_Close(*cap2)

  Say("Into a PureBasic image")
  *cap = WinCap_Open(gHwnd, #W - 1, #H)
  FirstPicture(*cap, *a)
  CreateImage(2, 50, 50, 32) : CreateImage(3, #W - 1, #H, 24)
  For i = 1 To 3                           ; 1 doesn't exist yet
    WinCap_SetBarColor(*cap, 0)            ; so there's a new picture
    r1 = WinCap_GrabImage(*cap, i, 0)
    bad = 0
    If IsImage(i) And StartDrawing(ImageOutput(i))
      For y = 0 To #H - 1 Step 7
        For x = 0 To #W - 2 Step 3
          If Point(x, y) & $FFFFFF <> PixelAt(*a, #W - 1, x, y) : bad + 1 : EndIf
        Next
      Next
      StopDrawing()
    Else
      bad = -1
    EndIf
    Check(Bool(r1 = 1 And bad = 0 And ImageWidth(i) = #W - 1), StringField("a new image,a 32-bit image of the wrong size,a 24-bit image", i, ",") + ": wrong pixels " + Str(bad))
  Next
  WinCap_Close(*cap)

  Say("The mouse pointer")
  Ask(#AskTop)
  ci\cbSize = SizeOf(CURSORINFO)
  For i = 1 To 10                          ; again if someone moves the mouse meanwhile
    Ask(#AskToPointer)
    GetCursorPos_(@pt1)
    *cap = WinCap_Open(gHwnd, #W, #H)
    FirstPicture(*cap, *a) : Settle(*cap, *a)
    WinCap_SetPointer(*cap, #True)
    r1 = FirstPicture(*cap, *b) : Settle(*cap, *b)
    WinCap_SetPointer(*cap, #False)
    r2 = FirstPicture(*cap, *c) : Settle(*cap, *c)
    WinCap_Close(*cap)
    GetCursorPos_(@pt2)
    GetCursorInfo_(@ci)
    If PeekQ(@pt1) = PeekQ(@pt2) And ci\flags = 1 : Break : EndIf
  Next
  n = 0
  For x = 0 To #W * #H * 3 - 1 : If PeekA(*a + x) <> PeekA(*b + x) : n + 1 : EndIf : Next
  Compare(*a, *c, #W * #H * 3, @most)
  If i <= 10
    Check(Bool(r1 = 1 And n > 30 And n < 30000), "shown: values that differ " + Str(n) + " (try " + Str(i) + ")")
    Check(Bool(r2 = 1 And most = 0), "hidden again: biggest difference from before " + Str(most))
  Else
    Say("        not checked: the mouse kept moving, or Windows shows no pointer")
  EndIf
  Ask(#AskNotTop) : Ask(#AskReset)

  Say("The list of windows")
  title$ = "WindowCapture test helper " + Str(GetCurrentProcessId_())
  program = RunProgram(ProgramFilename(), "--window " + Chr(34) + title$ + Chr(34), "", #PB_Program_Open | #PB_Program_Hide)   ; hides its console
  Delay(1500)
  n = WinCap_Windows(found())
  good = 0 : bad = 0
  ForEach found()
    If found()\handle = gHwnd Or found()\handle = gOther : bad + 1 : EndIf
    If found()\title = title$
      good = found()\handle
      t$ = found()\program + ", class " + found()\class + ", " + Str(found()\width) + " x " + Str(found()\height)
    EndIf
  Next
  Check(Bool(good And bad = 0 And n = ListSize(found()) And FindString(t$, GetFilePart(ProgramFilename()))), Str(n) + " windows, without this program's own. Another program's: " + t$)
  *cap = WinCap_Open(good, #W, #H)
  r1 = FirstPicture(*cap, *a)
  Check(Bool(r1 = 1 And PixelAt(*a, #W, #W / 2, #H / 2) = RGB(12, 34, 56)), "its picture, result " + Str(r1) + ", color " + Hex(PixelAt(*a, #W, #W / 2, #H / 2)))
  If program : KillProgram(program) : CloseProgram(program) : EndIf   ; the helper that was started above
  Delay(500)
  r1 = WinCap_Grab(*cap, *a, 50) : r2 = WinCap_Grab(*cap, *a, 50)
  Check(Bool(r1 = -3 And r2 = -3), "after that program ends: " + Str(r1) + ", " + Str(r2))
  WinCap_Close(*cap)
  n = WinCap_Children(gHwnd, found()) : bad = 0
  ForEach found()
    If found()\handle = gPane : bad + 1 : EndIf
  Next
  Check(Bool(bad = 1 And WinCap_Children(0, found()) = 0), Str(n) + " windows inside the test window, with the right one among them")

  Say("Two windows at once, both moving, for 5 seconds")
  gMoving = #True
  w1\hwnd = gHwnd : w1\mark = RGB(250, 248, 240) : w2\hwnd = gOther : w2\mark = RGB(0, 0, 200)
  w1\thread = CreateThread(@Keep(), @w1) : w2\thread = CreateThread(@Keep(), @w2)
  Delay(5000)
  w1\stop = #True : w2\stop = #True
  WaitThread(w1\thread) : WaitThread(w2\thread)
  Check(Bool(w1\count > 150 And w2\count > 150 And w1\wrong = 0 And w2\wrong = 0), "pictures " + Str(w1\count) + " and " + Str(w2\count) + ", of the wrong window " + Str(w1\wrong + w2\wrong) + ", longest " + StrD(w1\most, 2) + " and " + StrD(w2\most, 2) + " ms")

  Say("Speed, with a window that keeps moving, 5 seconds each")
  Speed("PptCapture                  ", 0)
  Speed("WindowCapture, new method   ", #WinCap_NewMethod)
  Speed("WindowCapture, backup method", #WinCap_BackupMethod)
  gMoving = #False
  Delay(300)

  Say("Threads")
  good = 0 : bad = 0 : n = 0 : x = 0
  For i = 1 To 40                          ; a new thread each time, every fourth with COM set up its own way
    ClearStructure(@w1, Worker)
    w1\hwnd = gOther : w1\mark = RGB(0, 0, 200) : w1\sta = Bool(i % 4 = 0)
    If i > 20 : w1\hwnd = gHwnd : w1\mark = RGB(250, 248, 240) : EndIf
    WaitThread(CreateThread(@Once(), @w1))
    good + Bool(w1\result = 1) : bad + w1\wrong : n + w1\dpiSame : x + Bool(w1\comFree Or w1\sta)
  Next
  Check(Bool(good = 40 And bad = 0 And n = 40 And x = 40), "a new thread and capture 40 times: pictures " + Str(good) + ", wrong " + Str(bad) + ", pixel setting left alone " + Str(n) + ", COM left alone " + Str(x))
  *cap = WinCap_Open(gHwnd, #W, #H)
  good = 0 : bad = 0
  For i = 1 To 40                          ; one capture, passed from thread to thread
    ClearStructure(@w1, Worker)
    w1\cap = *cap : w1\hwnd = gHwnd : w1\mark = RGB(250, 248, 240) : w1\sta = Bool(i % 4 = 0)
    WaitThread(CreateThread(@Once(), @w1))
    good + Bool(w1\result = 1) : bad + w1\wrong
  Next
  Check(Bool(good = 40 And bad = 0), "one capture used by 40 threads in turn: pictures " + Str(good) + ", wrong " + Str(bad))
  WinCap_Close(*cap)

  Say("Opening and closing 200 times")
  good = 0
  before = 0
  For i = 1 To 200
    *cap = WinCap_Open(gHwnd, #W, #H)
    If FirstPicture(*cap, *b) = 1 : good + 1 : EndIf
    WinCap_Close(*cap)
    If i = 50 Or i = 125
      Delay(500)
      If i = 50 : before = Handles() : memory = Memory() : Else : mid = Handles() : EndIf
    EndIf
  Next
  Delay(500)
  i = Handles()
  Check(Bool(good = 200), "a picture every time: " + Str(good) + " of 200")
  Check(Bool(Memory() - memory < 30000000), "memory: " + Str(memory / 1000000) + " MB after 50, " + Str(Memory() / 1000000) + " MB after 200")
  ; Windows itself can keep one handle for every start (found with PptCapture and the C++ version). So do the same
  ; with PptCapture, and allow no more than 50 beyond that.
  Protected more.q = i - before, pptMore.q
  For i = 1 To 200
    pcStop()
    PptUntil(gHwnd, 0, 0, *a)
    If i = 50 : Delay(500) : pptMore = Handles() : EndIf
  Next
  Delay(500)
  pptMore = Handles() - pptMore
  pcStop()
  Check(Bool(more - pptMore < 50), "Windows handles kept after 150 more: PptCapture " + Str(pptMore) + ", WindowCapture " + Str(more) + " (" + Str(mid - before) + " in the first half)")

  Say("The window closes while capturing")
  *cap = WinCap_Open(gHwnd, #W, #H) : *cap2 = WinCap_Open(gHwnd, #W, #H)
  WinCap_SetMethod(*cap2, #WinCap_BackupMethod)
  FirstPicture(*cap, *b) : FirstPicture(*cap2, *b)
  Ask(#AskClose)
  For i = 1 To 20
    r1 = WinCap_Grab(*cap, *b, 20) : r2 = WinCap_Grab(*cap2, *b, 20)
  Next
  Check(Bool(r1 = -3 And r2 = -3), "new method " + Str(r1) + ", backup method " + Str(r2))
  WinCap_SetWindow(*cap, gOther)
  r1 = FirstPicture(*cap, *b)
  Check(Bool(r1 = 1 And PixelAt(*b, #W, #W / 4, #H / 4) = RGB(0, 0, 200)), "and the same capture with another window: " + Str(r1))
  WinCap_Close(*cap) : WinCap_Close(*cap2)

  Say("Wrong use")
  Check(Bool(WinCap_Open(gOther, 0, 100) = 0 And WinCap_Open(gOther, 100, 100000) = 0), "sizes that can't be are refused")
  *cap = WinCap_Open(0, #W, #H)
  Check(Bool(WinCap_Grab(*cap, *b) = -3 And WinCap_Grab(0, *b) = -1 And WinCap_Grab(*cap, 0) = -1), "no window, no capture, no memory: no crash")
  WinCap_Close(*cap) : WinCap_Close(0)
  FillMemory(*b, #W * #H * 3, 0) : r1 = WinCap_IsBlack(*b, #W, #H)
  FillMemory(*b, #W * #H * 3, 90) : r2 = WinCap_IsBlack(*b, #W, #H)
  Check(Bool(r1 And r2 = 0), "WinCap_IsBlack: black " + Str(r1) + ", gray " + Str(r2))

  If gFails
    Say(Str(gFails) + " WRONG")
  Else
    Say("ALL OK")
  EndIf
  gFinished = #True
EndProcedure

Procedure Draw(gadget, move)
  Protected i, w = DesktopScaledX(GadgetWidth(gadget)), h = DesktopScaledY(GadgetHeight(gadget))
  If StartDrawing(CanvasOutput(gadget))
    If gadget = 3                          ; four colors
      Box(0, 0, w, h, RGB(255, 255, 255))
      Box(0, 0, w / 2, h / 2, RGB(0, 0, 200))
      Box(w / 2, 0, w / 2, h / 2, RGB(200, 0, 0))
      Box(0, h / 2, w / 2, h / 2, RGB(200, 200, 0))
      Circle(w / 2, h / 2, 5 + move % 25, 0)
    Else
      Box(0, 0, w, h, RGB(250, 248, 240))
      For i = 0 To 255
        Box(i * w / 256, h - 60, w / 256 + 1, 60, RGB(i, 255 - i, (i * 3) & 255))
      Next
      DrawingMode(#PB_2DDrawing_Transparent)
      For i = 0 To 24
        DrawText(20 + i * 7, 20 + i * 24, "Small text must stay readable, line " + Str(i), RGB(i * 8, 20, 60))
        LineXY(w / 2, 20 + i * 11, w - 20, 40 + i * 23, RGB(200, i * 9, 0))
      Next
      Circle((move * 9) % w, h / 2, 60, RGB(220, 30, 30))
    EndIf
    StopDrawing()
  EndIf
EndProcedure

Define ev, thread, lib, moved, pt.POINT

If ProgramParameter(0) = "--window"        ; the helper: a window in another program
  OpenWindow(0, 200, 200, 640, 360, ProgramParameter(1), #PB_Window_SystemMenu)
  SetWindowColor(0, RGB(12, 34, 56))
  ShowWindow_(WindowID(0), #SW_SHOWNA) : ShowWindow_(WindowID(0), #SW_SHOWNA)   ; the first is ignored, as it was started hidden
  AddWindowTimer(0, 1, 60000)              ; never stays longer than a minute
  Repeat : ev = WaitWindowEvent() : Until ev = #PB_Event_CloseWindow Or ev = #PB_Event_Timer
  End
EndIf

OpenConsole()
If CreateFile(0, GetPathPart(ProgramFilename()) + "TestWindowCapture results.txt") = 0 : End 2 : EndIf
Say("WindowCapture tests, " + FormatDate("%yyyy-%mm-%dd %hh:%ii", Date()) + ", PureBasic " + StrF(#PB_Compiler_Version / 100, 2))
CompilerIf #PB_Compiler_Backend = #PB_Backend_C
  Say("Made with the C backend")
CompilerElse
  Say("Made with the ASM backend")
CompilerEndIf
lib = OpenLibrary(#PB_Any, "user32.dll")
getDpi = GetFunction(lib, "GetThreadDpiAwarenessContext")
OpenWindow(0, 60, 60, 1200, 760, "Window capture test - closes by itself", #PB_Window_SystemMenu | #PB_Window_SizeGadget | #PB_Window_MinimizeGadget)
CanvasGadget(0, 0, 0, 1200, 560)
ContainerGadget(1, 0, 560, 1200, 200)
CanvasGadget(2, 0, 0, 1200, 200)
CloseGadgetList()
OpenWindow(3, 700, 200, 800, 400, "Second test window", #PB_Window_SystemMenu)
CanvasGadget(3, 0, 0, 800, 400)
Draw(0, 0) : Draw(2, 0) : Draw(3, 0)
gHwnd = WindowID(0) : gPane = GadgetID(1) : gOther = WindowID(3)
SetActiveWindow(0)
AddWindowTimer(3, 1, 15)
thread = CreateThread(@Tests(), 0)
Repeat
  ev = WaitWindowEvent(20)
  If ev = #PB_Event_Timer And gMoving
    moved + 1
    Draw(0, moved) : Draw(3, moved)
  EndIf
  If gAsk
    Select gAsk
      Case #AskResize : ResizeWindow(gWin, #PB_Ignore, #PB_Ignore, gNewW, gNewH)
      Case #AskCover
        OpenWindow(1, 100, 80, 900, 600, "In the way")
        StickyWindow(1, #True)
      Case #AskUncover : CloseWindow(1)
      Case #AskReset
        ResizeWindow(0, 60, 60, 1200, 760)
        Draw(0, 0) : Draw(2, 0) : Draw(3, 0)
      Case #AskMinimize : SetWindowState(0, #PB_Window_Minimize)
      Case #AskRestore  : SetWindowState(0, #PB_Window_Normal)
      Case #AskHide     : HideWindow(0, #True)
      Case #AskShow     : HideWindow(0, #False)
      Case #AskClose    : CloseWindow(0)
      Case #AskToPointer
        GetCursorPos_(@pt)
        SetWindowPos_(gHwnd, 0, pt\x - 700, pt\y - 500, 0, 0, #SWP_NOSIZE | #SWP_NOZORDER | #SWP_NOACTIVATE)
      Case #AskTop    : StickyWindow(0, #True)
      Case #AskNotTop : StickyWindow(0, #False)
    EndSelect
    gAsk = 0 : gAnswered = #True
  EndIf
Until gFinished Or IsThread(thread) = 0
If gFinished = #False : Say("The test stopped early") : gFails + 1 : EndIf
CloseFile(0)
End Bool(gFails <> 0)
