; =============================================================================
;  WindowCapture  -  takes pictures of any window, even when other windows cover it
;
;    New method      Windows.Graphics.Capture (Windows 10 2004 and later): Windows hands over each new picture
;    Backup method   PrintWindow, slower, when the new one isn't available
;
;  Both give a top-down 24-bit picture (blue, green, red) in the size you ask for. The scaling averages the pixels,
;  so small text stays readable. With the new method it runs on the graphics card.
;
;    *cap = WinCap_Open(hwnd, 1280, 720)
;    result = WinCap_Grab(*cap, *picture, 100)       ; *picture: 1280 * 720 * 3 bytes
;    WinCap_Close(*cap)
;
;  You can have several captures at once, each in its own thread. Call WinCap_Grab, WinCap_GrabImage, WinCap_SetSize
;  and WinCap_Close for one capture from one thread at a time. The other functions can be called from any thread.
;
;  Everything here starts with WinCap_. Names that start with WinCapP_ are private and can change.
;  MIT License, see LICENSE.
; =============================================================================

CompilerIf #PB_Compiler_OS <> #PB_OS_Windows
  CompilerError "WindowCapture.pbi is for Windows only."
CompilerEndIf
CompilerIf #PB_Compiler_Processor <> #PB_Processor_x64
  CompilerError "WindowCapture.pbi needs the 64-bit (x64) PureBasic compiler."
CompilerEndIf

; ---- What WinCap_Grab returns: more than 0 means there's a picture ------------------------------
#WinCap_NewPicture = 1
#WinCap_NothingNew = 0                     ; the window hasn't changed: keep using the last picture
#WinCap_Failed     = -1                    ; couldn't capture, or the crop leaves nothing, or the child window is gone
#WinCap_Minimized  = -2                    ; minimized or hidden
#WinCap_Closed     = -3                    ; the window is gone, or none was set

; ---- WinCap_SetArea -----------------------------------------------------------------------------
#WinCap_Contents    = 0                    ; without title bar and borders
#WinCap_WholeWindow = 1                    ; with them, but without the shadow
#WinCap_Child       = 2                    ; one window inside the window, such as the page in a browser

; ---- WinCap_SetFit ------------------------------------------------------------------------------
#WinCap_Fit     = 0                        ; everything, with bars if the shapes differ
#WinCap_Fill    = 1                        ; no bars: trims the sides, or the top and bottom
#WinCap_Stretch = 2                        ; no bars and nothing trimmed, but out of shape

; ---- WinCap_SetMethod, and what WinCap_Method returns -------------------------------------------
#WinCap_Automatic    = 0                   ; WinCap_Method: nothing captured yet
#WinCap_NewMethod    = 1
#WinCap_BackupMethod = 2

Structure WinCap_Window                    ; for WinCap_Windows and WinCap_Children
  handle.i
  title.s
  program.s                                ; such as notepad.exe
  class.s
  width.l
  height.l
EndStructure

; =============================================================================
;  Private from here to "What you call"
; =============================================================================
#WinCapP_DeviceRemoved = $887A0005
#WinCapP_DeviceReset   = $887A0007
#WinCapP_Fail          = $80004005
#WinCapP_NotImpl       = $80004001
#WinCapP_Pending       = $8000000A
#WinCapP_BGRA8         = 87                ; the same number in Direct3D and in Windows.Graphics
#WinCapP_Buffers       = 3
#WinCapP_MinChild      = 120               ; smaller child windows aren't worth listing
#WinCapP_MaxSide       = 16384             ; the largest picture Direct3D can make

; how far the new method got, for WinCap_Report
Enumeration
  #WinCapP_StepNone
  #WinCapP_StepDevice
  #WinCapP_StepShader
  #WinCapP_StepRtDevice
  #WinCapP_StepItemFactory
  #WinCapP_StepItem
  #WinCapP_StepPoolFactory
  #WinCapP_StepPool
  #WinCapP_StepSession
  #WinCapP_StepStart
  #WinCapP_StepRunning
  #WinCapP_StepRender
EndEnumeration

; ---- Direct3D 11: only as many methods as needed, in the order Windows has them -----------------
Interface WinCapP_Device Extends IUnknown
  CreateBuffer.l(*pDesc, *pInitialData, *ppBuffer)
  CreateTexture1D.l(*pDesc, *pInitialData, *ppTexture1D)
  CreateTexture2D.l(*pDesc, *pInitialData, *ppTexture2D)
  CreateTexture3D.l(*pDesc, *pInitialData, *ppTexture3D)
  CreateShaderResourceView.l(*pResource, *pDesc, *ppSRView)
  CreateUnorderedAccessView.l(*pResource, *pDesc, *ppUAView)
  CreateRenderTargetView.l(*pResource, *pDesc, *ppRTView)
  CreateDepthStencilView.l(*pResource, *pDesc, *ppDepthStencilView)
  CreateInputLayout.l(*pInputElementDescs, NumElements.l, *pShaderBytecodeWithInputSignature, BytecodeLength.i, *ppInputLayout)
  CreateVertexShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppVertexShader)
  CreateGeometryShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppGeometryShader)
  CreateGeometryShaderWithStreamOutput.l(*pShaderBytecode, BytecodeLength.i, *pSODeclaration, NumEntries.l, *pBufferStrides, NumStrides.l, RasterizedStream.l, *pClassLinkage, *ppGeometryShader)
  CreatePixelShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppPixelShader)
  CreateHullShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppHullShader)
  CreateDomainShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppDomainShader)
  CreateComputeShader.l(*pShaderBytecode, BytecodeLength.i, *pClassLinkage, *ppComputeShader)
  CreateClassLinkage.l(*ppLinkage)
  CreateBlendState.l(*pBlendStateDesc, *ppBlendState)
  CreateDepthStencilState.l(*pDepthStencilDesc, *ppDepthStencilState)
  CreateRasterizerState.l(*pRasterizerDesc, *ppRasterizerState)
  CreateSamplerState.l(*pSamplerDesc, *ppSamplerState)
EndInterface

Interface WinCapP_Context Extends IUnknown
  GetDevice(*ppDevice)
  GetPrivateData.l(*guid, *pDataSize, *pData)
  SetPrivateData.l(*guid, DataSize.l, *pData)
  SetPrivateDataInterface.l(*guid, *pData)
  VSSetConstantBuffers(StartSlot.l, NumBuffers.l, *ppConstantBuffers)
  PSSetShaderResources(StartSlot.l, NumViews.l, *ppShaderResourceViews)
  PSSetShader(*pPixelShader, *ppClassInstances, NumClassInstances.l)
  PSSetSamplers(StartSlot.l, NumSamplers.l, *ppSamplers)
  VSSetShader(*pVertexShader, *ppClassInstances, NumClassInstances.l)
  DrawIndexed(IndexCount.l, StartIndexLocation.l, BaseVertexLocation.l)
  Draw(VertexCount.l, StartVertexLocation.l)
  Map.l(*pResource, Subresource.l, MapType.l, MapFlags.l, *pMappedResource)
  Unmap(*pResource, Subresource.l)
  PSSetConstantBuffers(StartSlot.l, NumBuffers.l, *ppConstantBuffers)
  IASetInputLayout(*pInputLayout)
  IASetVertexBuffers(StartSlot.l, NumBuffers.l, *ppVertexBuffers, *pStrides, *pOffsets)
  IASetIndexBuffer(*pIndexBuffer, Format.l, Offset.l)
  DrawIndexedInstanced(IndexCountPerInstance.l, InstanceCount.l, StartIndexLocation.l, BaseVertexLocation.l, StartInstanceLocation.l)
  DrawInstanced(VertexCountPerInstance.l, InstanceCount.l, StartVertexLocation.l, StartInstanceLocation.l)
  GSSetConstantBuffers(StartSlot.l, NumBuffers.l, *ppConstantBuffers)
  GSSetShader(*pShader, *ppClassInstances, NumClassInstances.l)
  IASetPrimitiveTopology(Topology.l)
  VSSetShaderResources(StartSlot.l, NumViews.l, *ppShaderResourceViews)
  VSSetSamplers(StartSlot.l, NumSamplers.l, *ppSamplers)
  Begin_(*pAsync)
  End_(*pAsync)
  GetData.l(*pAsync, *pData, DataSize.l, GetDataFlags.l)
  SetPredication(*pPredicate, PredicateValue.l)
  GSSetShaderResources(StartSlot.l, NumViews.l, *ppShaderResourceViews)
  GSSetSamplers(StartSlot.l, NumSamplers.l, *ppSamplers)
  OMSetRenderTargets(NumViews.l, *ppRenderTargetViews, *pDepthStencilView)
  OMSetRenderTargetsAndUnorderedAccessViews(NumRTVs.l, *ppRenderTargetViews, *pDepthStencilView, UAVStartSlot.l, NumUAVs.l, *ppUnorderedAccessViews, *pUAVInitialCounts)
  OMSetBlendState(*pBlendState, *BlendFactor, SampleMask.l)
  OMSetDepthStencilState(*pDepthStencilState, StencilRef.l)
  SOSetTargets(NumBuffers.l, *ppSOTargets, *pOffsets)
  DrawAuto()
  DrawIndexedInstancedIndirect(*pBufferForArgs, AlignedByteOffsetForArgs.l)
  DrawInstancedIndirect(*pBufferForArgs, AlignedByteOffsetForArgs.l)
  Dispatch(ThreadGroupCountX.l, ThreadGroupCountY.l, ThreadGroupCountZ.l)
  DispatchIndirect(*pBufferForArgs, AlignedByteOffsetForArgs.l)
  RSSetState(*pRasterizerState)
  RSSetViewports(NumViewports.l, *pViewports)
  RSSetScissorRects(NumRects.l, *pRects)
  CopySubresourceRegion(*pDstResource, DstSubresource.l, DstX.l, DstY.l, DstZ.l, *pSrcResource, SrcSubresource.l, *pSrcBox)
  CopyResource(*pDstResource, *pSrcResource)
  UpdateSubresource(*pDstResource, DstSubresource.l, *pDstBox, *pSrcData, SrcRowPitch.l, SrcDepthPitch.l)
  CopyStructureCount(*pDstBuffer, DstAlignedByteOffset.l, *pSrcView)
  ClearRenderTargetView(*pRenderTargetView, *ColorRGBA)
EndInterface
Interface WinCapP_Texture Extends IUnknown
  GetDevice(*device)
  GetPrivateData.l(*guid, *size, *bytes)
  SetPrivateData.l(*guid, size.l, *bytes)
  SetPrivateDataInterface.l(*guid, *bytes)
  GetType(*kind)
  SetEvictionPriority(priority.l)
  GetEvictionPriority.l()
  GetDesc(*desc)
EndInterface

Interface WinCapP_Blob Extends IUnknown
  GetBufferPointer.i()
  GetBufferSize.i()
EndInterface

Interface WinCapP_Multithread Extends IUnknown
  Enter()
  Leave()
  SetMultithreadProtected.l(on.l)
  GetMultithreadProtected.l()
EndInterface

; ---- Windows.Graphics.Capture ------------------------------------------------------------------
Interface WinCapP_Inspectable Extends IUnknown
  GetIids.l(*count, *ids)
  GetRuntimeClassName.l(*name)
  GetTrustLevel.l(*level)
EndInterface

Interface WinCapP_Closable Extends WinCapP_Inspectable
  Close.l()
EndInterface

Interface WinCapP_ItemInterop Extends IUnknown
  CreateForWindow.l(hwnd.i, *iid, *item)
  CreateForMonitor.l(monitor.i, *iid, *item)
EndInterface

Interface WinCapP_Item Extends WinCapP_Inspectable
  get_DisplayName.l(*name)
  get_Size.l(*size)
EndInterface

Interface WinCapP_Frame Extends WinCapP_Inspectable
  get_Surface.l(*surface)
  get_SystemRelativeTime.l(*time)
  get_ContentSize.l(*size)
EndInterface

Interface WinCapP_Session Extends WinCapP_Inspectable
  StartCapture.l()
EndInterface

Interface WinCapP_SessionFlag Extends WinCapP_Inspectable  ; Session2: mouse pointer, Session3: border. Same shape.
  get_Flag.l(*on)
  put_Flag.l(on.a)
EndInterface

; A size is two 32-bit numbers, which Windows passes as one 64-bit value
Interface WinCapP_Pool Extends WinCapP_Inspectable
  Recreate.l(*device, format.l, buffers.l, size.q)
  TryGetNextFrame.l(*frame)
  add_FrameArrived.l(*handler, *token)
  remove_FrameArrived.l(token.q)
  CreateCaptureSession.l(*item, *session)
EndInterface

Interface WinCapP_PoolStatics2 Extends WinCapP_Inspectable
  CreateFreeThreaded.l(*device, format.l, buffers.l, size.q, *pool)
EndInterface

Interface WinCapP_DxgiAccess Extends IUnknown
  GetInterface.l(*iid, *object)
EndInterface

; ---- Structures ---------------------------------------------------------------------------------
Structure WinCapP_Size
  StructureUnion
    both.q
    side.l[2]                              ; width, height
  EndStructureUnion
EndStructure

Structure WinCapP_TextureDesc
  Width.l
  Height.l
  MipLevels.l
  ArraySize.l
  Format.l
  SampleCount.l
  SampleQuality.l
  Usage.l
  BindFlags.l
  CPUAccessFlags.l
  MiscFlags.l
EndStructure

Structure WinCapP_BufferDesc
  ByteWidth.l
  Usage.l
  BindFlags.l
  CPUAccessFlags.l
  MiscFlags.l
  StructureByteStride.l
EndStructure

Structure WinCapP_SamplerDesc
  Filter.l
  AddressU.l
  AddressV.l
  AddressW.l
  MipLODBias.f
  MaxAnisotropy.l
  ComparisonFunc.l
  BorderColor.f[4]
  MinLOD.f
  MaxLOD.f
EndStructure

Structure WinCapP_RasterizerDesc
  FillMode.l
  CullMode.l
  FrontCounterClockwise.l
  DepthBias.l
  DepthBiasClamp.f
  SlopeScaledDepthBias.f
  DepthClipEnable.l
  ScissorEnable.l
  MultisampleEnable.l
  AntialiasedLineEnable.l
EndStructure

Structure WinCapP_Viewport
  x.f
  y.f
  w.f
  h.f
  minDepth.f
  maxDepth.f
EndStructure

Structure WinCapP_Mapped
  *pData
  RowPitch.l
  DepthPitch.l
EndStructure

Structure WinCapP_Constants                      ; must match "cbuffer C" in the shader
  orgX.f
  orgY.f
  stepX.f
  stepY.f
  texW.f
  texH.f
  dstX.f
  dstY.f
  tapsX.f
  tapsY.f
  sizeX.f
  sizeY.f
EndStructure

Structure WinCapP_Color
  c.f[4]
EndStructure

; What the caller wants. Can be changed from any thread, so WinCap_Grab works with a copy.
Structure WinCapP_Settings
  hwnd.i
  child.i
  w.l
  h.l
  area.l
  cropL.l
  cropT.l
  cropR.l
  cropB.l
  fit.l
  barColor.l
  pointer.l
  method.l
EndStructure

Structure WinCapP_Capture
  lock.i                                   ; guards the next two
  want.WinCapP_Settings
  changes.l                                ; counts up with every change

  now.WinCapP_Settings
  seen.l                                   ; the changes that are in now
  redraw.l                                 ; the last picture must be made again with new settings
  cur.i                                    ; the window, method and pointer that the capture was started with
  curMethod.l
  curPointer.l
  retry.q                                  ; when to try the new method again after it failed
  restartAt.q                              ; when to start again after a change of size, 0 = not needed
  fast.l
  methodNow.l
  stepNow.l
  hr.l
  borderOff.l
  starts.l                                 ; how often the new method was started
  pointerSet.l
  renderMs.d
  *picture                                 ; for WinCap_GrabImage

  dev.i                                    ; Direct3D
  ctx.i
  vs.i
  ps.i
  samp.i
  cb.i
  raster.i
  rt.i                                     ; the picture being made, and a copy the CPU can read
  rtv.i
  stage.i
  rtW.l
  rtH.l
  copy.i                                   ; the newest picture from Windows
  copyView.i
  rtDev.i                                  ; Windows.Graphics.Capture
  capItem.i
  capPool.i
  capSession.i
  poolSize.WinCapP_Size
  content.WinCapP_Size

  capDC.i                                  ; backup method
  capBmp.i
  capOld.i
  capW.l
  capH.l
  outDC.i
  outBmp.i
  outOld.i
  outW.l
  outH.l
  *outBits
  lastBackup.q
EndStructure

Structure WinCapP_Handles                  ; for listing windows
  List h.i()
EndStructure

; ---- Functions loaded by hand, so older versions of Windows can still start the program ----------
Prototype.l WinCapP_CreateDeviceProto(*adapter, driver.l, software.i, flags.l, *levels, levelCount.l, sdk.l, *device, *level, *context)
Prototype.l WinCapP_RtDeviceProto(*dxgi, *inspectable)
Prototype.l WinCapP_CompileProto(*source, size.i, *name, *defines, *include, *entry, *target, flags1.l, flags2.l, *code, *errors)
Prototype.l WinCapP_RoGetFactoryProto(hstring.i, *iid, *factory)
Prototype.l WinCapP_CreateStringProto(*text, length.l, *hstring)
Prototype.l WinCapP_DeleteStringProto(hstring.i)
Prototype.l WinCapP_DwmGetProto(hwnd.i, attr.l, *value, size.l)
Prototype.l WinCapP_PrintWindowProto(hwnd.i, dc.i, flags.l)
Prototype.i WinCapP_DpiContextProto(context.i)
Prototype.l WinCapP_MtaUsageProto(*cookie)
Prototype.l WinCapP_ProgramNameProto(process.i, flags.l, *buffer, *size)

; Shared by all captures. Filled once, by WinCapP_Load.
Global WinCapP_LoadLock = CreateMutex(), WinCapP_Loaded, WinCapP_ComReady, WinCapP_MtaCookie.i
Global WinCapP_CreateDevice.WinCapP_CreateDeviceProto, WinCapP_MakeRtDevice.WinCapP_RtDeviceProto, WinCapP_Compile.WinCapP_CompileProto
Global WinCapP_RoGetFactory.WinCapP_RoGetFactoryProto, WinCapP_CreateStr.WinCapP_CreateStringProto, WinCapP_DeleteStr.WinCapP_DeleteStringProto
Global WinCapP_DwmGet.WinCapP_DwmGetProto, WinCapP_PrintWin.WinCapP_PrintWindowProto, WinCapP_SetDpi.WinCapP_DpiContextProto
Global WinCapP_ProgramName.WinCapP_ProgramNameProto
Global WinCapP_IidItem.GUID, WinCapP_IidItemInterop.GUID, WinCapP_IidPoolStatics2.GUID, WinCapP_IidSession2.GUID
Global WinCapP_IidSession3.GUID, WinCapP_IidDxgiAccess.GUID, WinCapP_IidRtDevice.GUID, WinCapP_IidClosable.GUID
Global WinCapP_IidTex2D.GUID, WinCapP_IidDxgiDevice.GUID, WinCapP_IidMultithread.GUID

; =============================================================================
;  Small helpers
; =============================================================================
Procedure WinCapP_Load()
  Protected lib, mtaUsage.WinCapP_MtaUsageProto
  LockMutex(WinCapP_LoadLock)
  If WinCapP_Loaded = #False
    ; not in a DataSection, because that would come before the data of the program that includes this
    CLSIDFromString_("{79C3F95B-31F7-4EC2-A464-632EF5D30760}", @WinCapP_IidItem)
    CLSIDFromString_("{3628E81B-3CAC-4C60-B7F4-23CE0E0C3356}", @WinCapP_IidItemInterop)
    CLSIDFromString_("{589B103F-6BBC-5DF5-A991-02E28B3B66D5}", @WinCapP_IidPoolStatics2)
    CLSIDFromString_("{2C39AE40-7D2E-5044-804E-8B6799D4CF9E}", @WinCapP_IidSession2)
    CLSIDFromString_("{F2CDD966-22AE-5EA1-9596-3A289344C3BE}", @WinCapP_IidSession3)
    CLSIDFromString_("{A9B3D012-3DF2-4EE3-B8D1-8695F457D3C1}", @WinCapP_IidDxgiAccess)
    CLSIDFromString_("{A37624AB-8D5F-4650-9D3E-9EAE3D9BC670}", @WinCapP_IidRtDevice)
    CLSIDFromString_("{30D5A829-7FA4-4026-83BB-D75BAE4EA99E}", @WinCapP_IidClosable)
    CLSIDFromString_("{6F15AAF2-D208-4E89-9AB4-489535D34F9C}", @WinCapP_IidTex2D)
    CLSIDFromString_("{54EC77FA-1377-44E6-8C32-88FD5F44C84C}", @WinCapP_IidDxgiDevice)
    CLSIDFromString_("{9B7E4E00-342C-4106-A19F-4F2704F689F0}", @WinCapP_IidMultithread)
    lib = OpenLibrary(#PB_Any, "d3d11.dll")
    If lib
      WinCapP_CreateDevice = GetFunction(lib, "D3D11CreateDevice")
      WinCapP_MakeRtDevice = GetFunction(lib, "CreateDirect3D11DeviceFromDXGIDevice")
    EndIf
    lib = OpenLibrary(#PB_Any, "d3dcompiler_47.dll")
    If lib
      WinCapP_Compile = GetFunction(lib, "D3DCompile")
    EndIf
    lib = OpenLibrary(#PB_Any, "combase.dll")
    If lib
      WinCapP_RoGetFactory = GetFunction(lib, "RoGetActivationFactory")
      WinCapP_CreateStr    = GetFunction(lib, "WindowsCreateString")
      WinCapP_DeleteStr    = GetFunction(lib, "WindowsDeleteString")
      ; COM for every thread that hasn't set it up, without changing the threads themselves. Any Windows that has the
      ; new method has this too. Without it, the backup method is used, which needs no COM.
      mtaUsage = GetFunction(lib, "CoIncrementMTAUsage")
      If mtaUsage
        WinCapP_ComReady = Bool(mtaUsage(@WinCapP_MtaCookie) >= 0)
      EndIf
    EndIf
    lib = OpenLibrary(#PB_Any, "dwmapi.dll")
    If lib
      WinCapP_DwmGet = GetFunction(lib, "DwmGetWindowAttribute")
    EndIf
    lib = OpenLibrary(#PB_Any, "user32.dll")
    If lib
      WinCapP_PrintWin = GetFunction(lib, "PrintWindow")
      WinCapP_SetDpi   = GetFunction(lib, "SetThreadDpiAwarenessContext")
    EndIf
    lib = OpenLibrary(#PB_Any, "kernel32.dll")
    If lib
      WinCapP_ProgramName = GetFunction(lib, "QueryFullProcessImageNameW")
    EndIf
    WinCapP_Loaded = #True
  EndIf
  UnlockMutex(WinCapP_LoadLock)
EndProcedure

; Real pixels on every screen, for this thread. Returns what to give WinCapP_OldPixels afterwards.
Procedure.i WinCapP_RealPixels()
  Protected old.i
  If WinCapP_SetDpi
    old = WinCapP_SetDpi(-4)
    If old = 0                             ; before Windows 10 1703
      old = WinCapP_SetDpi(-3)
    EndIf
  EndIf
  ProcedureReturn old
EndProcedure

Procedure WinCapP_OldPixels(old.i)
  If old
    WinCapP_SetDpi(old)
  EndIf
EndProcedure

Procedure WinCapP_Fast(*c.WinCapP_Capture, on)     ; so that Delay(1) really is about 1 ms
  If on And *c\fast = #False
    timeBeginPeriod_(1)
    *c\fast = #True
  ElseIf on = #False And *c\fast
    timeEndPeriod_(1)
    *c\fast = #False
  EndIf
EndProcedure

Procedure WinCapP_Free(*variable.Integer)  ; releases the object in a variable, and empties it
  Protected object.IUnknown = *variable\i
  If object
    *variable\i = 0
    object\Release()
  EndIf
EndProcedure

Procedure WinCapP_CloseAndFree(*variable.Integer)
  Protected object.IUnknown = *variable\i, closer.WinCapP_Closable
  If object
    If object\QueryInterface(@WinCapP_IidClosable, @closer) >= 0 And closer
      closer\Close()
      closer\Release()
    EndIf
    WinCapP_Free(*variable)
  EndIf
EndProcedure

Procedure.l WinCapP_Factory(name$, *iid, *factory)
  Protected hstring.i, hr.l
  If WinCapP_ComReady = #False Or WinCapP_RoGetFactory = 0 Or WinCapP_CreateStr = 0 Or WinCapP_DeleteStr = 0
    ProcedureReturn #WinCapP_NotImpl
  EndIf
  hr = WinCapP_CreateStr(@name$, Len(name$), @hstring)
  If hr >= 0
    hr = WinCapP_RoGetFactory(hstring, *iid, *factory)
    WinCapP_DeleteStr(hstring)
  EndIf
  ProcedureReturn hr
EndProcedure

Procedure.i WinCapP_DeviceLost(hr.l)
  ProcedureReturn Bool((hr & $FFFFFFFF) = #WinCapP_DeviceRemoved Or (hr & $FFFFFFFF) = #WinCapP_DeviceReset)
EndProcedure

; The window on the screen, without its shadow
Procedure WinCapP_FrameRect(hwnd.i, *out.RECT)
  Protected ok
  If WinCapP_DwmGet
    ok = Bool(WinCapP_DwmGet(hwnd, 9, *out, SizeOf(RECT)) >= 0)
  EndIf
  If ok = #False
    GetWindowRect_(hwnd, *out)
  EndIf
EndProcedure

; The part to use, in pixels from the top left of the captured picture, which is at originX, originY on the screen
Procedure.i WinCapP_Source(*s.WinCapP_Settings, originX, originY, *out.RECT)
  Protected p.RECT, aw, ah, fw, fh, aspect.d
  Select *s\area
    Case #WinCap_WholeWindow
      WinCapP_FrameRect(*s\hwnd, @p)
    Case #WinCap_Child
      If IsChild_(*s\hwnd, *s\child) = 0 Or IsWindowVisible_(*s\child) = 0 Or GetWindowRect_(*s\child, @p) = 0
        ProcedureReturn #False
      EndIf
    Default
      If GetClientRect_(*s\hwnd, @p) = 0
        ProcedureReturn #False
      EndIf
      MapWindowPoints_(*s\hwnd, 0, @p, 2)
  EndSelect
  p\left + *s\cropL : p\right - *s\cropR
  p\top + *s\cropT : p\bottom - *s\cropB
  aw = p\right - p\left : ah = p\bottom - p\top
  If aw < 2 Or ah < 2
    ProcedureReturn #False
  EndIf
  fw = aw : fh = ah
  If *s\fit = #WinCap_Fill                 ; the largest part with the picture's shape, from the middle
    aspect = *s\w / (1.0 * *s\h)
    If aw > ah * aspect
      fw = Int(ah * aspect + 0.5)
    Else
      fh = Int(aw / aspect + 0.5)
    EndIf
  EndIf
  *out\left   = p\left - originX + (aw - fw) / 2
  *out\top    = p\top - originY + (ah - fh) / 2
  *out\right  = *out\left + fw
  *out\bottom = *out\top + fh
  ProcedureReturn #True
EndProcedure

Procedure.i WinCapP_Clip(*r.RECT, w, h)    ; #False if nothing is left
  If *r\left < 0 : *r\left = 0 : EndIf
  If *r\top < 0 : *r\top = 0 : EndIf
  If *r\right > w : *r\right = w : EndIf
  If *r\bottom > h : *r\bottom = h : EndIf
  ProcedureReturn Bool(*r\right - *r\left >= 2 And *r\bottom - *r\top >= 2)
EndProcedure

; Where it goes in the finished picture
Procedure WinCapP_Target(*s.WinCapP_Settings, *from.RECT, *d.RECT)
  Protected W = *s\w, H = *s\h, dw = W, dh = H, sw = *from\right - *from\left, sh = *from\bottom - *from\top
  If *s\fit = #WinCap_Fit
    If sw * H > sh * W
      dh = sh * W / sw
    Else
      dw = sw * H / sh
    EndIf
    If W - dw <= 2 : dw = W : EndIf        ; a one-pixel rounding gap isn't a real bar
    If H - dh <= 2 : dh = H : EndIf
    If dw < 1 : dw = 1 : EndIf
    If dh < 1 : dh = 1 : EndIf
  EndIf
  *d\left = (W - dw) / 2 : *d\top = (H - dh) / 2
  *d\right = *d\left + dw : *d\bottom = *d\top + dh
EndProcedure

; =============================================================================
;  New method
; =============================================================================
Procedure.l WinCapP_CompileShader(*source, entry$, target$, *code)
  Protected *entry = Ascii(entry$), *target = Ascii(target$), errors.i, hr.l
  hr = WinCapP_Compile(*source, MemorySize(*source) - 1, 0, 0, 0, *entry, *target, 0, 0, *code, @errors)
  WinCapP_Free(@errors)
  FreeMemory(*entry)
  FreeMemory(*target)
  ProcedureReturn hr
EndProcedure

Procedure.l WinCapP_MakeShaders(*c.WinCapP_Capture)
  Protected dev.WinCapP_Device = *c\dev, code.WinCapP_Blob, src$, *src, hr.l
  Protected sd.WinCapP_SamplerDesc, bd.WinCapP_BufferDesc, rd.WinCapP_RasterizerDesc
  *c\stepNow = #WinCapP_StepShader
  If WinCapP_Compile = 0
    ProcedureReturn #WinCapP_NotImpl
  EndIf
  src$ = "Texture2D t:register(t0); SamplerState s:register(s0);" + #LF$ +
         "cbuffer C:register(b0){ float2 org; float2 stp; float2 tex; float2 dst; float2 taps; float2 size; };" + #LF$ +
         "float4 VS(uint i:SV_VertexID):SV_Position{ return float4(i==1?3.0:-1.0, i==2?3.0:-1.0, 0, 1); }" + #LF$ +
         "float4 PS(float4 p:SV_Position):SV_Target{" + #LF$ +
         "  float2 a = org + floor(p.xy - dst)*stp; float4 c = 0; int nx=(int)taps.x, ny=(int)taps.y;" + #LF$ +
         "  [loop] for(int y=0;y<ny;y++) [loop] for(int x=0;x<nx;x++)" + #LF$ +
         "    c += t.SampleLevel(s, clamp(a + (float2(x,y)+0.5)/taps*stp, org+0.5, org+size-0.5)/tex, 0);" + #LF$ +
         "  return c/(taps.x*taps.y); }" + #LF$
  *src = Ascii(src$)
  hr = WinCapP_CompileShader(*src, "VS", "vs_4_0", @code)
  If hr >= 0
    hr = dev\CreateVertexShader(code\GetBufferPointer(), code\GetBufferSize(), 0, @*c\vs)
    WinCapP_Free(@code)
  EndIf
  If hr >= 0
    hr = WinCapP_CompileShader(*src, "PS", "ps_4_0", @code)
  EndIf
  If hr >= 0
    hr = dev\CreatePixelShader(code\GetBufferPointer(), code\GetBufferSize(), 0, @*c\ps)
    WinCapP_Free(@code)
  EndIf
  FreeMemory(*src)
  If hr < 0
    ProcedureReturn hr
  EndIf

  sd\Filter = $15                          ; linear
  sd\AddressU = 3 : sd\AddressV = 3 : sd\AddressW = 3      ; clamp
  sd\ComparisonFunc = 1                    ; never (not used)
  sd\MaxLOD = 3.402823466e+38
  hr = dev\CreateSamplerState(@sd, @*c\samp)
  If hr < 0
    ProcedureReturn hr
  EndIf
  rd\FillMode = 3                          ; solid
  rd\CullMode = 1                          ; none
  rd\DepthClipEnable = 1
  hr = dev\CreateRasterizerState(@rd, @*c\raster)
  If hr < 0
    ProcedureReturn hr
  EndIf
  bd\ByteWidth = SizeOf(WinCapP_Constants)
  bd\BindFlags = 4                         ; constant buffer
  ProcedureReturn dev\CreateBuffer(@bd, 0, @*c\cb)
EndProcedure

Procedure.l WinCapP_InitDevice(*c.WinCapP_Capture)
  Protected hr.l, ctx.WinCapP_Context, mt.WinCapP_Multithread
  If *c\dev
    ProcedureReturn 0
  EndIf
  *c\stepNow = #WinCapP_StepDevice
  If WinCapP_CreateDevice = 0
    ProcedureReturn #WinCapP_NotImpl
  EndIf
  hr = WinCapP_CreateDevice(0, 1, 0, $20, 0, 0, 7, @*c\dev, 0, @*c\ctx)       ; the graphics card
  If hr < 0
    hr = WinCapP_CreateDevice(0, 5, 0, $20, 0, 0, 7, @*c\dev, 0, @*c\ctx)     ; or Windows' software version of one
  EndIf
  If hr < 0
    ProcedureReturn hr
  EndIf
  ctx = *c\ctx
  If ctx\QueryInterface(@WinCapP_IidMultithread, @mt) >= 0 And mt
    mt\SetMultithreadProtected(1)
    mt\Release()
  EndIf
  ProcedureReturn WinCapP_MakeShaders(*c)
EndProcedure

Procedure.l WinCapP_EnsureTarget(*c.WinCapP_Capture, W, H)
  Protected d.WinCapP_TextureDesc, dev.WinCapP_Device = *c\dev, hr.l
  If *c\rt And *c\stage And *c\rtv And *c\rtW = W And *c\rtH = H
    ProcedureReturn 0
  EndIf
  WinCapP_Free(@*c\rtv) : WinCapP_Free(@*c\rt) : WinCapP_Free(@*c\stage)
  d\Width = W : d\Height = H : d\MipLevels = 1 : d\ArraySize = 1
  d\Format = #WinCapP_BGRA8 : d\SampleCount = 1
  d\BindFlags = $20                        ; render target
  hr = dev\CreateTexture2D(@d, 0, @*c\rt)
  If hr >= 0
    hr = dev\CreateRenderTargetView(*c\rt, 0, @*c\rtv)
  EndIf
  If hr >= 0
    d\BindFlags = 0
    d\Usage = 3                            ; staging
    d\CPUAccessFlags = $20000              ; read
    hr = dev\CreateTexture2D(@d, 0, @*c\stage)
  EndIf
  *c\rtW = W : *c\rtH = H
  ProcedureReturn hr
EndProcedure

; Four bytes a pixel to three. Writes four at a time, so the last pixel is done by itself.
Procedure WinCapP_PackRow(*from.Long, *to.Long, count)
  Protected *last = *from + (count - 1) * 4, *end.Ascii
  While *from < *last
    *to\l = *from\l
    *from + 4
    *to + 3
  Wend
  *end = *to
  *end\a = *from\l & $FF         : *end + 1
  *end\a = (*from\l >> 8) & $FF  : *end + 1
  *end\a = (*from\l >> 16) & $FF
EndProcedure

; Makes the finished picture from the newest one Windows gave
Procedure.l WinCapP_Render(*c.WinCapP_Capture, *bgr)
  Protected *s.WinCapP_Settings = @*c\now, W = *s\w, H = *s\h, ctx.WinCapP_Context = *c\ctx, copy.WinCapP_Texture = *c\copy
  Protected fr.RECT, s.RECT, d.RECT, desc.WinCapP_TextureDesc, k.WinCapP_Constants, bar.WinCapP_Color, vp.WinCapP_Viewport
  Protected m.WinCapP_Mapped, hr.l, none.i, sw, sh, y
  If *c\copy = 0 Or *c\copyView = 0
    ProcedureReturn #WinCapP_Pending
  EndIf
  WinCapP_FrameRect(*s\hwnd, @fr)
  If WinCapP_Source(*s, fr\left, fr\top, @s) = #False Or WinCapP_Clip(@s, *c\content\side[0], *c\content\side[1]) = #False
    ProcedureReturn #WinCapP_Fail
  EndIf
  sw = s\right - s\left : sh = s\bottom - s\top

  *c\stepNow = #WinCapP_StepRender
  hr = WinCapP_EnsureTarget(*c, W, H)
  If hr < 0
    ProcedureReturn hr
  EndIf
  copy\GetDesc(@desc)
  WinCapP_Target(*s, @s, @d)
  k\orgX = s\left : k\orgY = s\top
  k\stepX = sw / (1.0 * (d\right - d\left)) : k\stepY = sh / (1.0 * (d\bottom - d\top))
  k\texW = desc\Width : k\texH = desc\Height
  k\dstX = d\left : k\dstY = d\top
  k\sizeX = sw : k\sizeY = sh             ; never blends in what's next to this part, such as the title bar
  ; average the window's pixels under each pixel of the picture, so small text stays readable
  k\tapsX = Round(k\stepX - 0.01, #PB_Round_Up)
  k\tapsY = Round(k\stepY - 0.01, #PB_Round_Up)
  If k\tapsX < 1 : k\tapsX = 1 : ElseIf k\tapsX > 4 : k\tapsX = 4 : EndIf
  If k\tapsY < 1 : k\tapsY = 1 : ElseIf k\tapsY > 4 : k\tapsY = 4 : EndIf

  ctx\UpdateSubresource(*c\cb, 0, 0, @k, 0, 0)
  bar\c[0] = Red(*s\barColor) / 255.0 : bar\c[1] = Green(*s\barColor) / 255.0 : bar\c[2] = Blue(*s\barColor) / 255.0
  bar\c[3] = 1.0
  ctx\ClearRenderTargetView(*c\rtv, @bar)
  ctx\OMSetRenderTargets(1, @*c\rtv, 0)
  vp\x = d\left : vp\y = d\top : vp\w = d\right - d\left : vp\h = d\bottom - d\top : vp\maxDepth = 1.0
  ctx\RSSetViewports(1, @vp)
  ctx\RSSetState(*c\raster)
  ctx\IASetPrimitiveTopology(4)            ; triangles
  ctx\VSSetShader(*c\vs, 0, 0)
  ctx\PSSetShader(*c\ps, 0, 0)
  ctx\PSSetConstantBuffers(0, 1, @*c\cb)
  ctx\PSSetSamplers(0, 1, @*c\samp)
  ctx\PSSetShaderResources(0, 1, @*c\copyView)
  ctx\Draw(3, 0)
  ctx\PSSetShaderResources(0, 1, @none)
  ctx\CopyResource(*c\stage, *c\rt)
  hr = ctx\Map(*c\stage, 0, 1, 0, @m)
  If hr < 0
    ProcedureReturn hr
  EndIf
  For y = 0 To H - 1
    WinCapP_PackRow(m\pData + y * m\RowPitch, *bgr + y * W * 3, W)
  Next
  ctx\Unmap(*c\stage, 0)
  *c\stepNow = #WinCapP_StepRunning
  ProcedureReturn 0
EndProcedure

Procedure WinCapP_StopCapture(*c.WinCapP_Capture)
  *c\restartAt = 0
  WinCapP_CloseAndFree(@*c\capSession)
  WinCapP_CloseAndFree(@*c\capPool)
  WinCapP_Free(@*c\capItem)
  WinCapP_Free(@*c\copyView)
  WinCapP_Free(@*c\copy)
EndProcedure

Procedure WinCapP_Shutdown(*c.WinCapP_Capture)
  WinCapP_StopCapture(*c)
  WinCapP_CloseAndFree(@*c\rtDev)
  WinCapP_Free(@*c\rtv) : WinCapP_Free(@*c\rt) : WinCapP_Free(@*c\stage)
  WinCapP_Free(@*c\cb) : WinCapP_Free(@*c\samp) : WinCapP_Free(@*c\raster) : WinCapP_Free(@*c\ps) : WinCapP_Free(@*c\vs)
  WinCapP_Free(@*c\ctx) : WinCapP_Free(@*c\dev)
EndProcedure

Procedure.l WinCapP_StartCapture2(*c.WinCapP_Capture)
  Protected hr.l, dxgi.i, inspectable.IUnknown, interop.WinCapP_ItemInterop, statics.WinCapP_PoolStatics2
  Protected dev.WinCapP_Device, item.WinCapP_Item, pool.WinCapP_Pool, session.WinCapP_Session, flag.WinCapP_SessionFlag
  hr = WinCapP_InitDevice(*c)
  If hr < 0
    ProcedureReturn hr
  EndIf
  If *c\rtDev = 0
    *c\stepNow = #WinCapP_StepRtDevice
    If WinCapP_MakeRtDevice = 0 Or WinCapP_ComReady = #False
      ProcedureReturn #WinCapP_NotImpl
    EndIf
    dev = *c\dev
    hr = dev\QueryInterface(@WinCapP_IidDxgiDevice, @dxgi)
    If hr < 0
      ProcedureReturn hr
    EndIf
    hr = WinCapP_MakeRtDevice(dxgi, @inspectable)
    WinCapP_Free(@dxgi)
    If hr < 0
      ProcedureReturn hr
    EndIf
    hr = inspectable\QueryInterface(@WinCapP_IidRtDevice, @*c\rtDev)
    inspectable\Release()
    If hr < 0
      ProcedureReturn hr
    EndIf
  EndIf

  *c\stepNow = #WinCapP_StepItemFactory
  hr = WinCapP_Factory("Windows.Graphics.Capture.GraphicsCaptureItem", @WinCapP_IidItemInterop, @interop)
  If hr < 0
    ProcedureReturn hr
  EndIf
  *c\stepNow = #WinCapP_StepItem
  hr = interop\CreateForWindow(*c\now\hwnd, @WinCapP_IidItem, @item)
  interop\Release()
  If hr < 0
    ProcedureReturn hr
  EndIf
  *c\capItem = item
  item\get_Size(@*c\poolSize)
  If *c\poolSize\side[0] < 1 Or *c\poolSize\side[1] < 1
    ProcedureReturn #WinCapP_Pending
  EndIf

  *c\stepNow = #WinCapP_StepPoolFactory
  hr = WinCapP_Factory("Windows.Graphics.Capture.Direct3D11CaptureFramePool", @WinCapP_IidPoolStatics2, @statics)
  If hr < 0
    ProcedureReturn hr
  EndIf
  *c\stepNow = #WinCapP_StepPool
  hr = statics\CreateFreeThreaded(*c\rtDev, #WinCapP_BGRA8, #WinCapP_Buffers, *c\poolSize\both, @pool)
  statics\Release()
  If hr < 0
    ProcedureReturn hr
  EndIf
  *c\capPool = pool
  *c\stepNow = #WinCapP_StepSession
  hr = pool\CreateCaptureSession(item, @session)
  If hr < 0
    ProcedureReturn hr
  EndIf
  *c\capSession = session
  ; the mouse pointer, and no yellow frame (Windows 11). Fine if refused.
  If session\QueryInterface(@WinCapP_IidSession2, @flag) >= 0 And flag
    *c\pointerSet = Bool(flag\put_Flag(*c\now\pointer) >= 0)
    flag\Release()
  EndIf
  flag = 0
  If session\QueryInterface(@WinCapP_IidSession3, @flag) >= 0 And flag
    *c\borderOff = Bool(flag\put_Flag(0) >= 0)
    flag\Release()
  EndIf
  *c\stepNow = #WinCapP_StepStart
  *c\starts + 1
  hr = session\StartCapture()
  If hr >= 0
    *c\stepNow = #WinCapP_StepRunning
  EndIf
  ProcedureReturn hr
EndProcedure

Procedure.l WinCapP_StartCapture(*c.WinCapP_Capture)
  Protected hr.l
  WinCapP_StopCapture(*c)
  hr = WinCapP_StartCapture2(*c)
  If hr < 0
    WinCapP_StopCapture(*c)
    If *c\stepNow <= #WinCapP_StepShader   ; half a device is no use: start over next time
      WinCapP_Shutdown(*c)
    EndIf
  EndIf
  ProcedureReturn hr
EndProcedure

; #True if a newer picture arrived
Procedure.i WinCapP_Poll(*c.WinCapP_Capture)
  Protected pool.WinCapP_Pool = *c\capPool, dev.WinCapP_Device = *c\dev, ctx.WinCapP_Context = *c\ctx, copy.WinCapP_Texture = *c\copy
  Protected frame.WinCapP_Frame, newer.WinCapP_Frame, surface.IUnknown, access.WinCapP_DxgiAccess, tex.WinCapP_Texture
  Protected d.WinCapP_TextureDesc, c.WinCapP_TextureDesc, size.WinCapP_Size, ok
  If pool = 0
    ProcedureReturn #False
  EndIf
  Repeat                                   ; keep only the newest
    newer = 0
    If pool\TryGetNextFrame(@newer) < 0 Or newer = 0
      Break
    EndIf
    WinCapP_CloseAndFree(@frame)
    frame = newer
  ForEver
  If frame = 0
    ProcedureReturn #False
  EndIf

  frame\get_ContentSize(@size)
  If frame\get_Surface(@surface) >= 0 And surface
    If surface\QueryInterface(@WinCapP_IidDxgiAccess, @access) >= 0 And access
      access\GetInterface(@WinCapP_IidTex2D, @tex)
      access\Release()
    EndIf
    If tex
      tex\GetDesc(@d)
      If copy
        copy\GetDesc(@c)
      EndIf
      If copy = 0 Or c\Width <> d\Width Or c\Height <> d\Height
        WinCapP_Free(@*c\copyView) : WinCapP_Free(@*c\copy)
        d\BindFlags = 8                    ; can be read by a shader
        d\MiscFlags = 0 : d\CPUAccessFlags = 0 : d\Usage = 0
        If dev\CreateTexture2D(@d, 0, @*c\copy) >= 0
          dev\CreateShaderResourceView(*c\copy, 0, @*c\copyView)
        EndIf
      EndIf
      If *c\copyView
        ctx\CopyResource(*c\copy, tex)
        *c\content\both = size\both
        ok = #True
      EndIf
      tex\Release()
    EndIf
    surface\Release()
  EndIf
  WinCapP_CloseAndFree(@frame)
  If size\side[0] > 0 And size\side[1] > 0 And size\both <> *c\poolSize\both
    pool\Recreate(*c\rtDev, #WinCapP_BGRA8, #WinCapP_Buffers, size\both)
    *c\poolSize\both = size\both
    ok = #False                            ; this one may be cut off; the next is right
    *c\restartAt = ElapsedMilliseconds() + 250   ; but if the window is still, no next one comes: see WinCapP_GrabNow
  EndIf
  If ok
    *c\restartAt = 0
  EndIf
  ProcedureReturn ok
EndProcedure

; =============================================================================
;  Backup method
; =============================================================================
Procedure.i WinCapP_GrabBackup(*c.WinCapP_Capture, *bgr)
  Protected *s.WinCapP_Settings = @*c\now, W = *s\w, H = *s\h
  Protected r.RECT, s.RECT, d.RECT, all.RECT, bi.BITMAPINFO, ww, wh, screen, brush
  If WinCapP_PrintWin = 0 Or GetWindowRect_(*s\hwnd, @r) = 0
    ProcedureReturn #False
  EndIf
  ww = r\right - r\left : wh = r\bottom - r\top
  If ww < 2 Or wh < 2 Or WinCapP_Source(*s, r\left, r\top, @s) = #False Or WinCapP_Clip(@s, ww, wh) = #False
    ProcedureReturn #False
  EndIf
  If *c\capDC = 0
    *c\capDC = CreateCompatibleDC_(0)
    *c\outDC = CreateCompatibleDC_(0)
  EndIf
  If *c\capBmp = 0 Or ww > *c\capW Or wh > *c\capH
    If *c\capBmp
      SelectObject_(*c\capDC, *c\capOld)
      DeleteObject_(*c\capBmp)
    EndIf
    If ww > *c\capW : *c\capW = ww : EndIf
    If wh > *c\capH : *c\capH = wh : EndIf
    screen = GetDC_(0)
    *c\capBmp = CreateCompatibleBitmap_(screen, *c\capW, *c\capH)
    ReleaseDC_(0, screen)
    *c\capOld = SelectObject_(*c\capDC, *c\capBmp)
  EndIf
  If *c\outBmp = 0 Or *c\outW <> W Or *c\outH <> H
    If *c\outBmp
      SelectObject_(*c\outDC, *c\outOld)
      DeleteObject_(*c\outBmp)
    EndIf
    bi\bmiHeader\biSize = SizeOf(BITMAPINFOHEADER)
    bi\bmiHeader\biWidth = W
    bi\bmiHeader\biHeight = -H
    bi\bmiHeader\biPlanes = 1
    bi\bmiHeader\biBitCount = 24
    *c\outBits = 0
    *c\outBmp = CreateDIBSection_(*c\outDC, @bi, #DIB_RGB_COLORS, @*c\outBits, 0, 0)
    *c\outOld = SelectObject_(*c\outDC, *c\outBmp)
    *c\outW = W : *c\outH = H
  EndIf
  If *c\capBmp = 0 Or *c\outBmp = 0 Or *c\outBits = 0
    ProcedureReturn #False
  EndIf
  If WinCapP_PrintWin(*s\hwnd, *c\capDC, 2) = 0   ; 2 = everything, including what the graphics card draws
    ProcedureReturn #False
  EndIf
  WinCapP_Target(*s, @s, @d)
  all\right = W : all\bottom = H
  brush = CreateSolidBrush_(*s\barColor & $FFFFFF)
  FillRect_(*c\outDC, @all, brush)
  DeleteObject_(brush)
  SetStretchBltMode_(*c\outDC, 4)          ; averages pixels
  SetBrushOrgEx_(*c\outDC, 0, 0, 0)
  StretchBlt_(*c\outDC, d\left, d\top, d\right - d\left, d\bottom - d\top, *c\capDC, s\left, s\top, s\right - s\left, s\bottom - s\top, #SRCCOPY)
  GdiFlush_()
  ; GDI pads each line to a multiple of four bytes
  Protected y, pitch = (W * 3 + 3) & ~3
  For y = 0 To H - 1
    CopyMemory(*c\outBits + y * pitch, *bgr + y * W * 3, W * 3)
  Next
  ProcedureReturn #True
EndProcedure

Procedure WinCapP_FreeBackup(*c.WinCapP_Capture)
  If *c\capBmp
    SelectObject_(*c\capDC, *c\capOld)
    DeleteObject_(*c\capBmp)
  EndIf
  If *c\outBmp
    SelectObject_(*c\outDC, *c\outOld)
    DeleteObject_(*c\outBmp)
  EndIf
  If *c\capDC : DeleteDC_(*c\capDC) : EndIf
  If *c\outDC : DeleteDC_(*c\outDC) : EndIf
EndProcedure

; =============================================================================
;  Both methods
; =============================================================================
Procedure.i WinCapP_GrabNow(*c.WinCapP_Capture, *bgr, waitMs)
  Protected stopAt.q, t1.q, t2.q, freq.q, wait
  If *c\now\hwnd = 0 Or IsWindow_(*c\now\hwnd) = 0
    WinCapP_StopCapture(*c)
    WinCapP_Fast(*c, #False)
    ProcedureReturn #WinCap_Closed
  EndIf
  If IsIconic_(*c\now\hwnd) Or IsWindowVisible_(*c\now\hwnd) = 0
    WinCapP_StopCapture(*c)                ; so it starts afresh, with a new picture, when the window is back
    WinCapP_Fast(*c, #False)
    *c\retry = 0
    ProcedureReturn #WinCap_Minimized
  EndIf
  WinCapP_Fast(*c, #True)
  If *c\now\hwnd <> *c\cur Or *c\now\method <> *c\curMethod Or *c\now\pointer <> *c\curPointer
    WinCapP_StopCapture(*c)
    *c\cur = *c\now\hwnd : *c\curMethod = *c\now\method : *c\curPointer = *c\now\pointer
    *c\retry = 0
  EndIf
  If *c\restartAt And ElapsedMilliseconds() >= *c\restartAt
    WinCapP_StopCapture(*c)                ; the size changed and no picture followed. A fresh start always gives one.
    *c\retry = 0
  EndIf
  If *c\capSession = 0 And *c\now\method <> #WinCap_BackupMethod And ElapsedMilliseconds() >= *c\retry
    *c\hr = WinCapP_StartCapture(*c)
    *c\retry = ElapsedMilliseconds() + 5000
    If WinCapP_DeviceLost(*c\hr)
      WinCapP_Shutdown(*c)
    EndIf
  EndIf

  stopAt = ElapsedMilliseconds() + waitMs
  QueryPerformanceFrequency_(@freq)
  If *c\capSession
    *c\methodNow = #WinCap_NewMethod
    Repeat
      QueryPerformanceCounter_(@t1)
      If WinCapP_Poll(*c)
        Break
      EndIf
      If *c\redraw And *c\copyView And *c\restartAt = 0
        Break                              ; nothing new in the window, but there are new settings
      EndIf
      If ElapsedMilliseconds() >= stopAt Or *c\changes <> *c\seen
        ProcedureReturn #WinCap_NothingNew
      EndIf
      Delay(1)
    ForEver
    *c\hr = WinCapP_Render(*c, *bgr)
    If *c\hr < 0
      *c\redraw = #True                    ; keep trying, also if the window is still
      If WinCapP_DeviceLost(*c\hr)
        WinCapP_Shutdown(*c)
        *c\retry = 0
      EndIf
      ProcedureReturn #WinCap_Failed
    EndIf
  ElseIf *c\now\method = #WinCap_NewMethod
    ProcedureReturn #WinCap_Failed
  Else
    ; This one makes a picture whenever it's asked, so keep it to about 60 a second
    wait = *c\lastBackup + 16 - ElapsedMilliseconds()
    If wait > 0 And *c\redraw = #False
      If wait > waitMs
        Delay(waitMs)
        ProcedureReturn #WinCap_NothingNew
      EndIf
      Delay(wait)
    EndIf
    *c\lastBackup = ElapsedMilliseconds()
    *c\methodNow = #WinCap_BackupMethod
    QueryPerformanceCounter_(@t1)
    If WinCapP_GrabBackup(*c, *bgr) = #False
      ProcedureReturn #WinCap_Failed
    EndIf
  EndIf
  QueryPerformanceCounter_(@t2)
  *c\renderMs = (t2 - t1) * 1000.0 / freq
  *c\redraw = #False
  ProcedureReturn #WinCap_NewPicture
EndProcedure

Procedure.s WinCapP_ProgramOf(hwnd.i)
  Protected pid.l, process.i, size.l = 1024, name$, *buffer
  GetWindowThreadProcessId_(hwnd, @pid)
  process = OpenProcess_($1000, 0, pid)    ; only to ask its name
  If process
    *buffer = AllocateMemory(2050)
    If *buffer
      If WinCapP_ProgramName And WinCapP_ProgramName(process, 0, *buffer, @size)
        name$ = GetFilePart(PeekS(*buffer))
      EndIf
      FreeMemory(*buffer)
    EndIf
    CloseHandle_(process)
  EndIf
  ProcedureReturn name$
EndProcedure

Procedure.i WinCapP_IsOwn(hwnd.i)          ; this program's own windows
  Protected pid.l
  GetWindowThreadProcessId_(hwnd, @pid)
  ProcedureReturn Bool(pid = GetCurrentProcessId_())
EndProcedure

Procedure.i WinCapP_EnumProc(hwnd.i, *found.WinCapP_Handles)
  AddElement(*found\h())
  *found\h() = hwnd
  ProcedureReturn #True
EndProcedure

Procedure.i WinCapP_WorthListing(hwnd.i)
  Protected cloaked.l
  If IsWindowVisible_(hwnd) = 0 Or GetWindowTextLength_(hwnd) = 0 Or WinCapP_IsOwn(hwnd)
    ProcedureReturn #False
  EndIf
  If GetWindowLongPtr_(hwnd, #GWL_EXSTYLE) & #WS_EX_TOOLWINDOW
    ProcedureReturn #False
  EndIf
  If WinCapP_DwmGet                        ; cloaked: open, but Windows doesn't show it, such as on another desktop
    If WinCapP_DwmGet(hwnd, 14, @cloaked, 4) >= 0 And cloaked
      ProcedureReturn #False
    EndIf
  EndIf
  ProcedureReturn #True
EndProcedure

Procedure WinCapP_Describe(hwnd.i, *w.WinCap_Window)
  Protected *buffer = AllocateMemory(2050), r.RECT
  *w\handle = hwnd
  If *buffer
    If GetWindowText_(hwnd, *buffer, 1024) : *w\title = PeekS(*buffer) : EndIf
    If GetClassName_(hwnd, *buffer, 1024) : *w\class = PeekS(*buffer) : EndIf
    FreeMemory(*buffer)
  EndIf
  *w\program = WinCapP_ProgramOf(hwnd)
  WinCapP_FrameRect(hwnd, @r)
  *w\width = r\right - r\left : *w\height = r\bottom - r\top
EndProcedure

; =============================================================================
;  What you call
; =============================================================================

; Returns the capture, or 0 if it failed. The capture itself starts with the first WinCap_Grab.
Procedure.i WinCap_Open(hwnd.i, width, height)
  Protected *c.WinCapP_Capture
  If width < 1 Or height < 1 Or width > #WinCapP_MaxSide Or height > #WinCapP_MaxSide
    ProcedureReturn 0
  EndIf
  WinCapP_Load()
  *c = AllocateStructure(WinCapP_Capture)
  If *c
    *c\lock = CreateMutex()
    *c\want\hwnd = hwnd : *c\want\w = width : *c\want\h = height
    *c\changes = 1                         ; so the first WinCap_Grab takes the settings
    *c\borderOff = -1 : *c\pointerSet = -1
  EndIf
  ProcedureReturn *c
EndProcedure

; Stops and frees everything. Don't use the capture after this.
Procedure WinCap_Close(*cap)
  Protected *c.WinCapP_Capture = *cap
  If *c
    WinCapP_Shutdown(*c)
    WinCapP_FreeBackup(*c)
    WinCapP_Fast(*c, #False)
    If *c\picture : FreeMemory(*c\picture) : EndIf
    FreeMutex(*c\lock)
    FreeStructure(*c)
  EndIf
EndProcedure

Procedure WinCap_SetWindow(*cap, hwnd.i)   ; another window, with the same settings. A child window has to be set again.
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\hwnd = hwnd
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

; The picture's size. *picture must have room for width * height * 3 bytes at the next WinCap_Grab.
Procedure WinCap_SetSize(*cap, width, height)
  Protected *c.WinCapP_Capture = *cap
  If width < 1 Or height < 1 Or width > #WinCapP_MaxSide Or height > #WinCapP_MaxSide
    ProcedureReturn #False
  EndIf
  LockMutex(*c\lock)
  *c\want\w = width : *c\want\h = height
  *c\changes + 1
  UnlockMutex(*c\lock)
  ProcedureReturn #True
EndProcedure

Procedure WinCap_SetArea(*cap, area, child.i = 0)  ; #WinCap_Contents, #WinCap_WholeWindow or #WinCap_Child
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\area = area : *c\want\child = child
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

Procedure WinCap_SetCrop(*cap, left, top, right, bottom)   ; in the window's real pixels, taken off before fitting
  Protected *c.WinCapP_Capture = *cap
  If left < 0 : left = 0 : EndIf
  If top < 0 : top = 0 : EndIf
  If right < 0 : right = 0 : EndIf
  If bottom < 0 : bottom = 0 : EndIf
  LockMutex(*c\lock)
  *c\want\cropL = left : *c\want\cropT = top : *c\want\cropR = right : *c\want\cropB = bottom
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

Procedure WinCap_SetFit(*cap, fit)         ; #WinCap_Fit, #WinCap_Fill or #WinCap_Stretch
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\fit = fit
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

Procedure WinCap_SetBarColor(*cap, color)  ; RGB(), black to begin with
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\barColor = color & $FFFFFF
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

Procedure WinCap_SetPointer(*cap, show)    ; the mouse pointer. Hidden to begin with, and always with the backup method.
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\pointer = Bool(show <> 0)
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

Procedure WinCap_SetMethod(*cap, method)   ; #WinCap_Automatic, #WinCap_NewMethod or #WinCap_BackupMethod
  Protected *c.WinCapP_Capture = *cap
  LockMutex(*c\lock)
  *c\want\method = method
  *c\changes + 1
  UnlockMutex(*c\lock)
EndProcedure

; Puts a top-down 24-bit picture (blue, green, red, no padding) in *picture, and waits up to waitMs for a new one.
; Returns #WinCap_NewPicture, #WinCap_NothingNew, #WinCap_Failed, #WinCap_Minimized or #WinCap_Closed.
Procedure.i WinCap_Grab(*cap, *picture, waitMs = 0)
  Protected *c.WinCapP_Capture = *cap, old.i, result
  If *c = 0 Or *picture = 0
    ProcedureReturn #WinCap_Failed
  EndIf
  LockMutex(*c\lock)
  If *c\seen <> *c\changes
    CopyStructure(@*c\want, @*c\now, WinCapP_Settings)
    *c\seen = *c\changes
    *c\redraw = #True
  EndIf
  UnlockMutex(*c\lock)
  If waitMs < 0 : waitMs = 0 : EndIf
  old = WinCapP_RealPixels()
  result = WinCapP_GrabNow(*c, *picture, waitMs)
  WinCapP_OldPixels(old)
  ProcedureReturn result
EndProcedure

; The same, into a PureBasic image. It's made or resized if needed.
Procedure.i WinCap_GrabImage(*cap, image, waitMs = 0)
  Protected *c.WinCapP_Capture = *cap, result, w, h, x, y, pitch, format, *row, *from.Ascii, *to.Long
  If *c = 0
    ProcedureReturn #WinCap_Failed
  EndIf
  LockMutex(*c\lock)
  w = *c\want\w : h = *c\want\h
  UnlockMutex(*c\lock)
  If *c\picture = 0 Or MemorySize(*c\picture) <> w * h * 3
    If *c\picture : FreeMemory(*c\picture) : EndIf
    *c\picture = AllocateMemory(w * h * 3, #PB_Memory_NoClear)
  EndIf
  result = WinCap_Grab(*c, *c\picture, waitMs)
  If result <= 0
    ProcedureReturn result
  EndIf
  If IsImage(image) = 0
    If CreateImage(image, w, h, 24) = 0
      ProcedureReturn #WinCap_Failed
    EndIf
  ElseIf ImageWidth(image) <> w Or ImageHeight(image) <> h
    ResizeImage(image, w, h, #PB_Image_Raw)
  EndIf
  If StartDrawing(ImageOutput(image)) = 0
    ProcedureReturn #WinCap_Failed
  EndIf
  pitch = DrawingBufferPitch() : format = DrawingBufferPixelFormat()
  For y = 0 To h - 1
    If format & #PB_PixelFormat_ReversedY
      *row = DrawingBuffer() + (h - 1 - y) * pitch
    Else
      *row = DrawingBuffer() + y * pitch
    EndIf
    *from = *c\picture + y * w * 3
    Select format & ~#PB_PixelFormat_ReversedY
      Case #PB_PixelFormat_24Bits_BGR
        CopyMemory(*from, *row, w * 3)
      Case #PB_PixelFormat_32Bits_BGR
        *to = *row
        For x = 1 To w
          *to\l = PeekA(*from) | (PeekA(*from + 1) << 8) | (PeekA(*from + 2) << 16) | $FF000000
          *from + 3 : *to + 4
        Next
      Default
        result = #WinCap_Failed
    EndSelect
  Next
  StopDrawing()
  ProcedureReturn result
EndProcedure

; #True if a picture is all black, or nearly. Some programs open that way, or don't allow pictures.
Procedure.i WinCap_IsBlack(*picture, width, height)
  Protected *p.Ascii = *picture, *end = *picture + width * height * 3
  While *p < *end
    If *p\a > 12
      ProcedureReturn #False
    EndIf
    *p + 97
  Wend
  ProcedureReturn #True
EndProcedure

Procedure.i WinCap_Method(*cap)            ; #WinCap_NewMethod or #WinCap_BackupMethod, 0 = nothing captured yet
  Protected *c.WinCapP_Capture = *cap
  ProcedureReturn *c\methodNow
EndProcedure

Procedure.d WinCap_RenderMs(*cap)          ; how long the last picture took, not counting any wait for it
  Protected *c.WinCapP_Capture = *cap
  ProcedureReturn *c\renderMs
EndProcedure

Procedure.s WinCap_Report(*cap)            ; one line for when something doesn't work
  Protected *c.WinCapP_Capture = *cap, where$ = "not started", method$ = "none"
  Select *c\stepNow
    Case #WinCapP_StepDevice      : where$ = "D3D11CreateDevice"
    Case #WinCapP_StepShader      : where$ = "shader"
    Case #WinCapP_StepRtDevice    : where$ = "CreateDirect3D11DeviceFromDXGIDevice"
    Case #WinCapP_StepItemFactory : where$ = "GraphicsCaptureItem factory"
    Case #WinCapP_StepItem        : where$ = "CreateForWindow"
    Case #WinCapP_StepPoolFactory : where$ = "frame pool factory"
    Case #WinCapP_StepPool        : where$ = "CreateFreeThreaded"
    Case #WinCapP_StepSession     : where$ = "CreateCaptureSession"
    Case #WinCapP_StepStart       : where$ = "StartCapture"
    Case #WinCapP_StepRunning     : where$ = "running"
    Case #WinCapP_StepRender      : where$ = "render"
  EndSelect
  Select *c\methodNow
    Case #WinCap_NewMethod    : method$ = "new"
    Case #WinCap_BackupMethod : method$ = "backup"
  EndSelect
  ProcedureReturn "method: " + method$ + ", new method: " + where$ + ", result 0x" + RSet(Hex(*c\hr, #PB_Long), 8, "0") +
                  ", border off " + Str(*c\borderOff) + ", pointer set " + Str(*c\pointerSet) + ", starts " + Str(*c\starts)
EndProcedure

; Fills a list with the windows a person would recognize, front to back, and returns how many.
; Leaves out hidden and tool windows, and this program's own.
Procedure.i WinCap_Windows(List windows.WinCap_Window())
  Protected found.WinCapP_Handles, old.i
  ClearList(windows())
  WinCapP_Load()
  old = WinCapP_RealPixels()
  EnumWindows_(@WinCapP_EnumProc(), @found)
  ForEach found\h()
    If WinCapP_WorthListing(found\h())
      AddElement(windows())
      WinCapP_Describe(found\h(), @windows())
      If windows()\class = "Progman"       ; the desktop
        DeleteElement(windows())
      EndIf
    EndIf
  Next
  WinCapP_OldPixels(old)
  ProcedureReturn ListSize(windows())
EndProcedure

; The same for the visible windows inside a window, widest first, for #WinCap_Child. Skips small ones.
Procedure.i WinCap_Children(hwnd.i, List children.WinCap_Window())
  Protected found.WinCapP_Handles, old.i, r.RECT
  ClearList(children())
  WinCapP_Load()
  old = WinCapP_RealPixels()
  If hwnd And IsWindow_(hwnd)              ; for window 0, Windows would list every window there is
    EnumChildWindows_(hwnd, @WinCapP_EnumProc(), @found)
  EndIf
  ForEach found\h()
    If IsWindowVisible_(found\h()) And GetWindowRect_(found\h(), @r)
      If r\right - r\left >= #WinCapP_MinChild And r\bottom - r\top >= #WinCapP_MinChild
        AddElement(children())
        WinCapP_Describe(found\h(), @children())
        children()\width = r\right - r\left : children()\height = r\bottom - r\top
      EndIf
    EndIf
  Next
  WinCapP_OldPixels(old)
  SortStructuredList(children(), #PB_Sort_Descending, OffsetOf(WinCap_Window\width), #PB_Long)
  ProcedureReturn ListSize(children())
EndProcedure

; The window under the mouse pointer, for a "drag this onto a window" control. 0 for this program's own.
Procedure.i WinCap_WindowAtPointer()
  Protected pt.POINT, hwnd.i, old.i
  WinCapP_Load()
  old = WinCapP_RealPixels()
  GetCursorPos_(@pt)
  hwnd = WindowFromPoint_(PeekQ(@pt))
  If hwnd
    hwnd = GetAncestor_(hwnd, 2)           ; the main window it belongs to
  EndIf
  If hwnd And WinCapP_IsOwn(hwnd)
    hwnd = 0
  EndIf
  WinCapP_OldPixels(old)
  ProcedureReturn hwnd
EndProcedure

; The smallest window inside a window that's under the mouse pointer, for #WinCap_Child. 0 if there's none.
Procedure.i WinCap_ChildAtPointer(hwnd.i)
  Protected NewList children.WinCap_Window(), pt.POINT, r.RECT, old.i, best.i, area.q, least.q
  WinCap_Children(hwnd, children())
  old = WinCapP_RealPixels()
  GetCursorPos_(@pt)
  ForEach children()
    GetWindowRect_(children()\handle, @r)
    If pt\x >= r\left And pt\x < r\right And pt\y >= r\top And pt\y < r\bottom
      area = children()\width * children()\height
      If best = 0 Or area < least
        best = children()\handle : least = area
      EndIf
    EndIf
  Next
  WinCapP_OldPixels(old)
  ProcedureReturn best
EndProcedure
