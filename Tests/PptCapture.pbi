; =============================================================================
;  PptCapture  -  takes pictures of the slide show window, for PPTCam
;
;  This does everything pptcapture.dll (C++) did, in PureBasic, so PPTCam needs no DLL of its own.
;
;    New method      Windows.Graphics.Capture (Windows 10 2004 and later): Windows hands over each new picture,
;                    even when other windows cover the show
;    Backup method   PrintWindow, slower, when the new one isn't available
;
;  Both give a top-down 24-bit picture (blue, green, red), scaled to the camera's size, with black bars if the
;  shapes differ. The scaling runs on the graphics card and averages the pixels, so small text stays readable.
;
;  Call pcGrab and pcStop from one thread only. The others can be called from any thread.
; =============================================================================

#PC_DEVICE_REMOVED = $887A0005
#PC_DEVICE_RESET   = $887A0007
#PC_E_FAIL         = $80004005
#PC_E_NOTIMPL      = $80004001
#PC_E_PENDING      = $8000000A
#PC_BGRA8          = 87                    ; the same number in Direct3D and in Windows.Graphics
#PC_BUFFERS        = 3

; how far the new method got, for the support details
Enumeration
  #PcStepNone
  #PcStepDevice
  #PcStepShader
  #PcStepRtDevice
  #PcStepItemFactory
  #PcStepItem
  #PcStepPoolFactory
  #PcStepPool
  #PcStepSession
  #PcStepStart
  #PcStepRunning
  #PcStepRender
EndEnumeration

; ---- Direct3D 11: only as many methods as needed, in the order Windows has them -----------------
Interface PCDevice Extends IUnknown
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

Interface PCContext Extends IUnknown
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
Interface PCTexture Extends IUnknown
  GetDevice(*device)
  GetPrivateData.l(*guid, *size, *bytes)
  SetPrivateData.l(*guid, size.l, *bytes)
  SetPrivateDataInterface.l(*guid, *bytes)
  GetType(*kind)
  SetEvictionPriority(priority.l)
  GetEvictionPriority.l()
  GetDesc(*desc)
EndInterface

Interface PCBlob Extends IUnknown
  GetBufferPointer.i()
  GetBufferSize.i()
EndInterface

Interface PCMultithread Extends IUnknown
  Enter()
  Leave()
  SetMultithreadProtected.l(on.l)
  GetMultithreadProtected.l()
EndInterface

; ---- Windows.Graphics.Capture ------------------------------------------------------------------
Interface PCInspectable Extends IUnknown
  GetIids.l(*count, *ids)
  GetRuntimeClassName.l(*name)
  GetTrustLevel.l(*level)
EndInterface

Interface PCClosable Extends PCInspectable
  Close.l()
EndInterface

Interface PCItemInterop Extends IUnknown
  CreateForWindow.l(hwnd.i, *iid, *item)
  CreateForMonitor.l(monitor.i, *iid, *item)
EndInterface

Interface PCItem Extends PCInspectable
  get_DisplayName.l(*name)
  get_Size.l(*size)
EndInterface

Interface PCFrame Extends PCInspectable
  get_Surface.l(*surface)
  get_SystemRelativeTime.l(*time)
  get_ContentSize.l(*size)
EndInterface

Interface PCSession Extends PCInspectable
  StartCapture.l()
EndInterface

Interface PCSessionFlag Extends PCInspectable  ; Session2: mouse pointer, Session3: border. Same shape.
  get_Flag.l(*on)
  put_Flag.l(on.a)
EndInterface

; A size is two 32-bit numbers, which Windows passes as one 64-bit value
Interface PCPool Extends PCInspectable
  Recreate.l(*device, format.l, buffers.l, size.q)
  TryGetNextFrame.l(*frame)
  add_FrameArrived.l(*handler, *token)
  remove_FrameArrived.l(token.q)
  CreateCaptureSession.l(*item, *session)
EndInterface

Interface PCPoolStatics2 Extends PCInspectable
  CreateFreeThreaded.l(*device, format.l, buffers.l, size.q, *pool)
EndInterface

Interface PCDxgiAccess Extends IUnknown
  GetInterface.l(*iid, *object)
EndInterface

; ---- Structures ---------------------------------------------------------------------------------
Structure PcWindow                         ; what to capture
  hwnd.i
  pane.i                                   ; only for a show that runs in a window
  scroll.i
  aspect.d                                 ; slide width / height
EndStructure

Structure PcSize
  StructureUnion
    both.q
    side.l[2]                              ; width, height
  EndStructureUnion
EndStructure

Structure PcTextureDesc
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

Structure PcBufferDesc
  ByteWidth.l
  Usage.l
  BindFlags.l
  CPUAccessFlags.l
  MiscFlags.l
  StructureByteStride.l
EndStructure

Structure PcSamplerDesc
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

Structure PcRasterizerDesc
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

Structure PcViewport
  x.f
  y.f
  w.f
  h.f
  minDepth.f
  maxDepth.f
EndStructure

Structure PcMapped
  *pData
  RowPitch.l
  DepthPitch.l
EndStructure

Structure PcConstants                      ; must match "cbuffer C" in the shader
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
  pad.f[2]
EndStructure

Structure PcColor
  c.f[4]
EndStructure

; ---- Functions loaded by hand, so older versions of Windows can still start the program ----------
Prototype.l PcCreateDeviceProto(*adapter, driver.l, software.i, flags.l, *levels, levelCount.l, sdk.l, *device, *level, *context)
Prototype.l PcRtDeviceProto(*dxgi, *inspectable)
Prototype.l PcCompileProto(*source, size.i, *name, *defines, *include, *entry, *target, flags1.l, flags2.l, *code, *errors)
Prototype.l PcRoGetFactoryProto(hstring.i, *iid, *factory)
Prototype.l PcCreateStringProto(*text, length.l, *hstring)
Prototype.l PcDeleteStringProto(hstring.i)
Prototype.l PcDwmGetProto(hwnd.i, attr.l, *value, size.l)
Prototype.l PcPrintWindowProto(hwnd.i, dc.i, flags.l)
Prototype.i PcDpiContextProto(context.i)
Prototype.l PcCoInitProto(*reserved, flags.l)

Global pcCreateDevice.PcCreateDeviceProto, pcMakeRtDevice.PcRtDeviceProto, pcCompile.PcCompileProto
Global pcRoGetFactory.PcRoGetFactoryProto, pcCreateStr.PcCreateStringProto, pcDeleteStr.PcDeleteStringProto
Global pcDwmGet.PcDwmGetProto, pcPrintWin.PcPrintWindowProto

; ---- State ----------------------------------------------------------------------------------------
Global pcReady, pcFast, pcCur.i, pcRetry.q, pcHr.l, pcStepNow, pcMethodNow
Global pcBorderOff = -1, pcCursorOff = -1
Global pcRenderMs.d                        ; how long the last picture took, not counting any wait for it

Global pcDev.PCDevice, pcCtx.PCContext
Global pcVs.i, pcPs.i, pcSamp.i, pcCb.i, pcRaster.i
Global pcRt.i, pcRtv.i, pcStage.i, pcRtW, pcRtH           ; the picture being made, and a copy the CPU can read
Global pcCopy.PCTexture, pcCopyView.i                     ; the newest picture from Windows
Global pcRtDev.i, pcCapItem.i, pcCapPool.i, pcCapSession.i
Global pcPoolSize.PcSize, pcContent.PcSize
Global pcRestartAt.q                       ; when to start the capture again after a change of size, 0 = not needed

Global pcCapDC.i, pcCapBmp.i, pcCapOld.i, pcCapW, pcCapH  ; backup method
Global pcOutDC.i, pcOutBmp.i, pcOutOld.i, pcOutW, pcOutH, *pcOutBits

DataSection
  PC_IID_Item:                             ; {79C3F95B-31F7-4EC2-A464-632EF5D30760}
  Data.l $79C3F95B
  Data.w $31F7, $4EC2
  Data.a $A4, $64, $63, $2E, $F5, $D3, $07, $60
  PC_IID_ItemInterop:                      ; {3628E81B-3CAC-4C60-B7F4-23CE0E0C3356}
  Data.l $3628E81B
  Data.w $3CAC, $4C60
  Data.a $B7, $F4, $23, $CE, $0E, $0C, $33, $56
  PC_IID_PoolStatics2:                     ; {589B103F-6BBC-5DF5-A991-02E28B3B66D5}
  Data.l $589B103F
  Data.w $6BBC, $5DF5
  Data.a $A9, $91, $02, $E2, $8B, $3B, $66, $D5
  PC_IID_Session2:                         ; {2C39AE40-7D2E-5044-804E-8B6799D4CF9E}
  Data.l $2C39AE40
  Data.w $7D2E, $5044
  Data.a $80, $4E, $8B, $67, $99, $D4, $CF, $9E
  PC_IID_Session3:                         ; {F2CDD966-22AE-5EA1-9596-3A289344C3BE}
  Data.l $F2CDD966
  Data.w $22AE, $5EA1
  Data.a $95, $96, $3A, $28, $93, $44, $C3, $BE
  PC_IID_DxgiAccess:                       ; {A9B3D012-3DF2-4EE3-B8D1-8695F457D3C1}
  Data.l $A9B3D012
  Data.w $3DF2, $4EE3
  Data.a $B8, $D1, $86, $95, $F4, $57, $D3, $C1
  PC_IID_RtDevice:                         ; {A37624AB-8D5F-4650-9D3E-9EAE3D9BC670}
  Data.l $A37624AB
  Data.w $8D5F, $4650
  Data.a $9D, $3E, $9E, $AE, $3D, $9B, $C6, $70
  PC_IID_Closable:                         ; {30D5A829-7FA4-4026-83BB-D75BAE4EA99E}
  Data.l $30D5A829
  Data.w $7FA4, $4026
  Data.a $83, $BB, $D7, $5B, $AE, $4E, $A9, $9E
  PC_IID_Tex2D:                            ; {6F15AAF2-D208-4E89-9AB4-489535D34F9C}
  Data.l $6F15AAF2
  Data.w $D208, $4E89
  Data.a $9A, $B4, $48, $95, $35, $D3, $4F, $9C
  PC_IID_DxgiDevice:                       ; {54EC77FA-1377-44E6-8C32-88FD5F44C84C}
  Data.l $54EC77FA
  Data.w $1377, $44E6
  Data.a $8C, $32, $88, $FD, $5F, $44, $C8, $4C
  PC_IID_Multithread:                      ; {9B7E4E00-342C-4106-A19F-4F2704F689F0}
  Data.l $9B7E4E00
  Data.w $342C, $4106
  Data.a $A1, $9F, $4F, $27, $04, $F6, $89, $F0
EndDataSection

; =============================================================================
;  Small helpers
; =============================================================================
Procedure pcFree(*variable.Integer)        ; releases the object in a variable, and empties it
  Protected object.IUnknown = *variable\i
  If object
    *variable\i = 0
    object\Release()
  EndIf
EndProcedure

Procedure pcCloseAndFree(*variable.Integer)
  Protected object.IUnknown = *variable\i, closer.PCClosable
  If object
    If object\QueryInterface(?PC_IID_Closable, @closer) >= 0 And closer
      closer\Close()
      closer\Release()
    EndIf
    pcFree(*variable)
  EndIf
EndProcedure

Procedure.l pcFactory(name$, *iid, *factory)
  Protected hstring.i, hr.l
  If pcRoGetFactory = 0 Or pcCreateStr = 0 Or pcDeleteStr = 0
    ProcedureReturn #PC_E_NOTIMPL
  EndIf
  hr = pcCreateStr(@name$, Len(name$), @hstring)
  If hr >= 0
    hr = pcRoGetFactory(hstring, *iid, *factory)
    pcDeleteStr(hstring)
  EndIf
  ProcedureReturn hr
EndProcedure

Procedure.i pcDeviceLost(hr.l)
  ProcedureReturn Bool((hr & $FFFFFFFF) = #PC_DEVICE_REMOVED Or (hr & $FFFFFFFF) = #PC_DEVICE_RESET)
EndProcedure

; Where the slide is, in pixels from the top left of the captured picture
Procedure.i pcSlideRect(*win.PcWindow, originX, originY, *out.RECT)
  Protected p.RECT, s.RECT, pt.POINT, aw, ah, fw, fh
  If *win\pane And IsWindowVisible_(*win\pane)
    GetWindowRect_(*win\pane, @p)
  Else
    If GetClientRect_(*win\hwnd, @p) = 0
      ProcedureReturn #False
    EndIf
    ClientToScreen_(*win\hwnd, @pt)
    p\left + pt\x : p\right + pt\x : p\top + pt\y : p\bottom + pt\y
  EndIf
  If *win\scroll And IsWindowVisible_(*win\scroll)
    If GetWindowRect_(*win\scroll, @s) And s\left > p\left And s\right >= p\right - 2
      p\right = s\left
    EndIf
  EndIf
  aw = p\right - p\left : ah = p\bottom - p\top
  If aw < 2 Or ah < 2
    ProcedureReturn #False
  EndIf
  fw = aw : fh = ah
  If *win\aspect > 0
    If aw > ah * *win\aspect
      fw = Int(ah * *win\aspect + 0.5)
    Else
      fh = Int(aw / *win\aspect + 0.5)
    EndIf
  EndIf
  *out\left   = p\left - originX + (aw - fw) / 2
  *out\top    = p\top - originY + (ah - fh) / 2
  *out\right  = *out\left + fw
  *out\bottom = *out\top + fh
  ProcedureReturn #True
EndProcedure

Procedure pcClip(*r.RECT, w, h)
  If *r\left < 0 : *r\left = 0 : EndIf
  If *r\top < 0 : *r\top = 0 : EndIf
  If *r\right > w : *r\right = w : EndIf
  If *r\bottom > h : *r\bottom = h : EndIf
EndProcedure

Procedure pcFitInside(sw, sh, W, H, *d.RECT)
  Protected dw = W, dh = H
  If sw * H > sh * W
    dh = sh * W / sw
  Else
    dw = sw * H / sh
  EndIf
  If W - dw <= 2 : dw = W : EndIf          ; a one-pixel rounding gap isn't a real bar
  If H - dh <= 2 : dh = H : EndIf
  *d\left = (W - dw) / 2 : *d\top = (H - dh) / 2
  *d\right = *d\left + dw : *d\bottom = *d\top + dh
EndProcedure

; =============================================================================
;  New method
; =============================================================================
Procedure.l pcCompileShader(*source, entry$, target$, *code)
  Protected *entry = Ascii(entry$), *target = Ascii(target$), errors.i, hr.l
  hr = pcCompile(*source, MemorySize(*source) - 1, 0, 0, 0, *entry, *target, 0, 0, *code, @errors)
  pcFree(@errors)
  FreeMemory(*entry)
  FreeMemory(*target)
  ProcedureReturn hr
EndProcedure

Procedure.l pcMakeShaders()
  Protected src$, *src, code.PCBlob, hr.l, sd.PcSamplerDesc, bd.PcBufferDesc, rd.PcRasterizerDesc
  pcStepNow = #PcStepShader
  If pcCompile = 0
    ProcedureReturn #PC_E_NOTIMPL
  EndIf
  src$ = "Texture2D t:register(t0); SamplerState s:register(s0);" + #LF$ +
         "cbuffer C:register(b0){ float2 org; float2 stp; float2 tex; float2 dst; float2 taps; float2 pad; };" + #LF$ +
         "float4 VS(uint i:SV_VertexID):SV_Position{ return float4(i==1?3.0:-1.0, i==2?3.0:-1.0, 0, 1); }" + #LF$ +
         "float4 PS(float4 p:SV_Position):SV_Target{" + #LF$ +
         "  float2 a = org + floor(p.xy - dst)*stp; float4 c = 0; int nx=(int)taps.x, ny=(int)taps.y;" + #LF$ +
         "  [loop] for(int y=0;y<ny;y++) [loop] for(int x=0;x<nx;x++)" + #LF$ +
         "    c += t.SampleLevel(s, (a + (float2(x,y)+0.5)/taps*stp)/tex, 0);" + #LF$ +
         "  return c/(taps.x*taps.y); }" + #LF$
  *src = Ascii(src$)
  hr = pcCompileShader(*src, "VS", "vs_4_0", @code)
  If hr >= 0
    hr = pcDev\CreateVertexShader(code\GetBufferPointer(), code\GetBufferSize(), 0, @pcVs)
    pcFree(@code)
  EndIf
  If hr >= 0
    hr = pcCompileShader(*src, "PS", "ps_4_0", @code)
  EndIf
  If hr >= 0
    hr = pcDev\CreatePixelShader(code\GetBufferPointer(), code\GetBufferSize(), 0, @pcPs)
    pcFree(@code)
  EndIf
  FreeMemory(*src)
  If hr < 0
    ProcedureReturn hr
  EndIf

  sd\Filter = $15                          ; linear
  sd\AddressU = 3 : sd\AddressV = 3 : sd\AddressW = 3      ; clamp
  sd\ComparisonFunc = 1                    ; never (not used)
  sd\MaxLOD = 3.402823466e+38
  hr = pcDev\CreateSamplerState(@sd, @pcSamp)
  If hr < 0
    ProcedureReturn hr
  EndIf
  rd\FillMode = 3                          ; solid
  rd\CullMode = 1                          ; none
  rd\DepthClipEnable = 1
  hr = pcDev\CreateRasterizerState(@rd, @pcRaster)
  If hr < 0
    ProcedureReturn hr
  EndIf
  bd\ByteWidth = SizeOf(PcConstants)
  bd\BindFlags = 4                         ; constant buffer
  ProcedureReturn pcDev\CreateBuffer(@bd, 0, @pcCb)
EndProcedure

Procedure.l pcInitDevice()
  Protected hr.l, mt.PCMultithread
  If pcDev
    ProcedureReturn 0
  EndIf
  pcStepNow = #PcStepDevice
  If pcCreateDevice = 0
    ProcedureReturn #PC_E_NOTIMPL
  EndIf
  hr = pcCreateDevice(0, 1, 0, $20, 0, 0, 7, @pcDev, 0, @pcCtx)       ; the graphics card
  If hr < 0
    hr = pcCreateDevice(0, 5, 0, $20, 0, 0, 7, @pcDev, 0, @pcCtx)     ; or Windows' software version of one
  EndIf
  If hr < 0
    ProcedureReturn hr
  EndIf
  If pcCtx\QueryInterface(?PC_IID_Multithread, @mt) >= 0 And mt
    mt\SetMultithreadProtected(1)
    mt\Release()
  EndIf
  ProcedureReturn pcMakeShaders()
EndProcedure

Procedure.l pcEnsureTarget(W, H)
  Protected d.PcTextureDesc, hr.l
  If pcRt And pcStage And pcRtv And pcRtW = W And pcRtH = H
    ProcedureReturn 0
  EndIf
  pcFree(@pcRtv) : pcFree(@pcRt) : pcFree(@pcStage)
  d\Width = W : d\Height = H : d\MipLevels = 1 : d\ArraySize = 1
  d\Format = #PC_BGRA8 : d\SampleCount = 1
  d\BindFlags = $20                        ; render target
  hr = pcDev\CreateTexture2D(@d, 0, @pcRt)
  If hr >= 0
    hr = pcDev\CreateRenderTargetView(pcRt, 0, @pcRtv)
  EndIf
  If hr >= 0
    d\BindFlags = 0
    d\Usage = 3                            ; staging
    d\CPUAccessFlags = $20000              ; read
    hr = pcDev\CreateTexture2D(@d, 0, @pcStage)
  EndIf
  pcRtW = W : pcRtH = H
  ProcedureReturn hr
EndProcedure

; Four bytes a pixel to three. Writes four at a time, so the last pixel is done by itself.
Procedure pcPackRow(*from.Long, *to.Long, count)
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

Procedure.l pcRender(*win.PcWindow, W, H, *bgr)
  Protected fr.RECT, s.RECT, d.RECT, desc.PcTextureDesc, c.PcConstants, black.PcColor, vp.PcViewport, m.PcMapped
  Protected hr.l, none.i, sw, sh, y, ok
  If pcCopy = 0 Or pcCopyView = 0
    ProcedureReturn #PC_E_PENDING
  EndIf
  If pcDwmGet
    ok = Bool(pcDwmGet(*win\hwnd, 9, @fr, SizeOf(RECT)) >= 0)           ; the window without its shadow
  EndIf
  If ok = #False
    GetWindowRect_(*win\hwnd, @fr)
  EndIf
  If pcSlideRect(*win, fr\left, fr\top, @s) = #False
    ProcedureReturn #PC_E_FAIL
  EndIf
  pcClip(@s, pcContent\side[0], pcContent\side[1])
  sw = s\right - s\left : sh = s\bottom - s\top
  If sw < 2 Or sh < 2
    ProcedureReturn #PC_E_FAIL
  EndIf

  pcStepNow = #PcStepRender
  hr = pcEnsureTarget(W, H)
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcCopy\GetDesc(@desc)
  pcFitInside(sw, sh, W, H, @d)
  c\orgX = s\left : c\orgY = s\top
  c\stepX = sw / (1.0 * (d\right - d\left)) : c\stepY = sh / (1.0 * (d\bottom - d\top))
  c\texW = desc\Width : c\texH = desc\Height
  c\dstX = d\left : c\dstY = d\top
  ; average the source pixels under each camera pixel, so small text stays readable
  c\tapsX = Round(c\stepX - 0.01, #PB_Round_Up)
  c\tapsY = Round(c\stepY - 0.01, #PB_Round_Up)
  If c\tapsX < 1 : c\tapsX = 1 : ElseIf c\tapsX > 4 : c\tapsX = 4 : EndIf
  If c\tapsY < 1 : c\tapsY = 1 : ElseIf c\tapsY > 4 : c\tapsY = 4 : EndIf

  pcCtx\UpdateSubresource(pcCb, 0, 0, @c, 0, 0)
  black\c[3] = 1.0
  pcCtx\ClearRenderTargetView(pcRtv, @black)
  pcCtx\OMSetRenderTargets(1, @pcRtv, 0)
  vp\x = d\left : vp\y = d\top : vp\w = d\right - d\left : vp\h = d\bottom - d\top : vp\maxDepth = 1.0
  pcCtx\RSSetViewports(1, @vp)
  pcCtx\RSSetState(pcRaster)
  pcCtx\IASetPrimitiveTopology(4)          ; triangles
  pcCtx\VSSetShader(pcVs, 0, 0)
  pcCtx\PSSetShader(pcPs, 0, 0)
  pcCtx\PSSetConstantBuffers(0, 1, @pcCb)
  pcCtx\PSSetSamplers(0, 1, @pcSamp)
  pcCtx\PSSetShaderResources(0, 1, @pcCopyView)
  pcCtx\Draw(3, 0)
  pcCtx\PSSetShaderResources(0, 1, @none)
  pcCtx\CopyResource(pcStage, pcRt)
  hr = pcCtx\Map(pcStage, 0, 1, 0, @m)
  If hr < 0
    ProcedureReturn hr
  EndIf
  For y = 0 To H - 1
    pcPackRow(m\pData + y * m\RowPitch, *bgr + y * W * 3, W)
  Next
  pcCtx\Unmap(pcStage, 0)
  pcStepNow = #PcStepRunning
  ProcedureReturn 0
EndProcedure

Procedure pcStopCapture()
  pcRestartAt = 0
  pcCloseAndFree(@pcCapSession)
  pcCloseAndFree(@pcCapPool)
  pcFree(@pcCapItem)
  pcFree(@pcCopyView)
  pcFree(@pcCopy)
EndProcedure

Procedure pcShutdown()
  pcStopCapture()
  pcCloseAndFree(@pcRtDev)
  pcFree(@pcRtv) : pcFree(@pcRt) : pcFree(@pcStage)
  pcFree(@pcCb) : pcFree(@pcSamp) : pcFree(@pcRaster) : pcFree(@pcPs) : pcFree(@pcVs)
  pcFree(@pcCtx) : pcFree(@pcDev)
EndProcedure

Procedure.l pcStartCapture2(hwnd.i)
  Protected hr.l, dxgi.i, inspectable.IUnknown, interop.PCItemInterop, statics.PCPoolStatics2
  Protected item.PCItem, pool.PCPool, session.PCSession, flag.PCSessionFlag
  hr = pcInitDevice()
  If hr < 0
    ProcedureReturn hr
  EndIf
  If pcRtDev = 0
    pcStepNow = #PcStepRtDevice
    If pcMakeRtDevice = 0
      ProcedureReturn #PC_E_NOTIMPL
    EndIf
    hr = pcDev\QueryInterface(?PC_IID_DxgiDevice, @dxgi)
    If hr < 0
      ProcedureReturn hr
    EndIf
    hr = pcMakeRtDevice(dxgi, @inspectable)
    pcFree(@dxgi)
    If hr < 0
      ProcedureReturn hr
    EndIf
    hr = inspectable\QueryInterface(?PC_IID_RtDevice, @pcRtDev)
    inspectable\Release()
    If hr < 0
      ProcedureReturn hr
    EndIf
  EndIf

  pcStepNow = #PcStepItemFactory
  hr = pcFactory("Windows.Graphics.Capture.GraphicsCaptureItem", ?PC_IID_ItemInterop, @interop)
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcStepNow = #PcStepItem
  hr = interop\CreateForWindow(hwnd, ?PC_IID_Item, @item)
  interop\Release()
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcCapItem = item
  item\get_Size(@pcPoolSize)
  If pcPoolSize\side[0] < 1 Or pcPoolSize\side[1] < 1
    ProcedureReturn #PC_E_PENDING
  EndIf

  pcStepNow = #PcStepPoolFactory
  hr = pcFactory("Windows.Graphics.Capture.Direct3D11CaptureFramePool", ?PC_IID_PoolStatics2, @statics)
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcStepNow = #PcStepPool
  hr = statics\CreateFreeThreaded(pcRtDev, #PC_BGRA8, #PC_BUFFERS, pcPoolSize\both, @pool)
  statics\Release()
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcCapPool = pool
  pcStepNow = #PcStepSession
  hr = pool\CreateCaptureSession(item, @session)
  If hr < 0
    ProcedureReturn hr
  EndIf
  pcCapSession = session
  ; no mouse pointer, and no yellow frame (Windows 11). Fine if refused.
  If session\QueryInterface(?PC_IID_Session2, @flag) >= 0 And flag
    pcCursorOff = Bool(flag\put_Flag(0) >= 0)
    flag\Release()
  EndIf
  flag = 0
  If session\QueryInterface(?PC_IID_Session3, @flag) >= 0 And flag
    pcBorderOff = Bool(flag\put_Flag(0) >= 0)
    flag\Release()
  EndIf
  pcStepNow = #PcStepStart
  hr = session\StartCapture()
  If hr >= 0
    pcStepNow = #PcStepRunning
  EndIf
  ProcedureReturn hr
EndProcedure

Procedure.l pcStartCapture(hwnd.i)
  Protected hr.l
  pcStopCapture()
  hr = pcStartCapture2(hwnd)
  If hr < 0
    pcStopCapture()
    If pcStepNow <= #PcStepShader          ; half a device is no use: start over next time
      pcShutdown()
    EndIf
  EndIf
  ProcedureReturn hr
EndProcedure

; #True if a newer picture arrived
Procedure.i pcPoll()
  Protected pool.PCPool = pcCapPool, frame.PCFrame, newer.PCFrame, surface.IUnknown, access.PCDxgiAccess
  Protected tex.PCTexture, d.PcTextureDesc, c.PcTextureDesc, size.PcSize, ok
  If pool = 0
    ProcedureReturn #False
  EndIf
  Repeat                                   ; keep only the newest
    newer = 0
    If pool\TryGetNextFrame(@newer) < 0 Or newer = 0
      Break
    EndIf
    pcCloseAndFree(@frame)
    frame = newer
  ForEver
  If frame = 0
    ProcedureReturn #False
  EndIf

  frame\get_ContentSize(@size)
  If frame\get_Surface(@surface) >= 0 And surface
    If surface\QueryInterface(?PC_IID_DxgiAccess, @access) >= 0 And access
      access\GetInterface(?PC_IID_Tex2D, @tex)
      access\Release()
    EndIf
    If tex
      tex\GetDesc(@d)
      If pcCopy
        pcCopy\GetDesc(@c)
      EndIf
      If pcCopy = 0 Or c\Width <> d\Width Or c\Height <> d\Height
        pcFree(@pcCopyView) : pcFree(@pcCopy)
        d\BindFlags = 8                    ; can be read by a shader
        d\MiscFlags = 0 : d\CPUAccessFlags = 0 : d\Usage = 0
        If pcDev\CreateTexture2D(@d, 0, @pcCopy) >= 0
          pcDev\CreateShaderResourceView(pcCopy, 0, @pcCopyView)
        EndIf
      EndIf
      If pcCopyView
        pcCtx\CopyResource(pcCopy, tex)
        pcContent\both = size\both
        ok = #True
      EndIf
      tex\Release()
    EndIf
    surface\Release()
  EndIf
  pcCloseAndFree(@frame)
  If size\side[0] > 0 And size\side[1] > 0 And size\both <> pcPoolSize\both
    pool\Recreate(pcRtDev, #PC_BGRA8, #PC_BUFFERS, size\both)
    pcPoolSize\both = size\both
    ok = #False                            ; this one may be cut off; the next is right
    pcRestartAt = ElapsedMilliseconds() + 250   ; but if the slide is still, no next one comes: see pcGrab
  EndIf
  If ok
    pcRestartAt = 0
  EndIf
  ProcedureReturn ok
EndProcedure

; =============================================================================
;  Backup method
; =============================================================================
Procedure.i pcGrabBackup(*win.PcWindow, W, H, *bgr)
  Protected r.RECT, s.RECT, d.RECT, bi.BITMAPINFO, ww, wh, screen
  If pcPrintWin = 0 Or GetWindowRect_(*win\hwnd, @r) = 0
    ProcedureReturn #False
  EndIf
  ww = r\right - r\left : wh = r\bottom - r\top
  If ww < 2 Or wh < 2 Or pcSlideRect(*win, r\left, r\top, @s) = #False
    ProcedureReturn #False
  EndIf
  pcClip(@s, ww, wh)
  If s\right - s\left < 2 Or s\bottom - s\top < 2
    ProcedureReturn #False
  EndIf
  If pcCapDC = 0
    pcCapDC = CreateCompatibleDC_(0)
    pcOutDC = CreateCompatibleDC_(0)
  EndIf
  If pcCapBmp = 0 Or ww > pcCapW Or wh > pcCapH
    If pcCapBmp
      SelectObject_(pcCapDC, pcCapOld)
      DeleteObject_(pcCapBmp)
    EndIf
    If ww > pcCapW : pcCapW = ww : EndIf
    If wh > pcCapH : pcCapH = wh : EndIf
    screen = GetDC_(0)
    pcCapBmp = CreateCompatibleBitmap_(screen, pcCapW, pcCapH)
    ReleaseDC_(0, screen)
    pcCapOld = SelectObject_(pcCapDC, pcCapBmp)
  EndIf
  If pcOutBmp = 0 Or pcOutW <> W Or pcOutH <> H
    If pcOutBmp
      SelectObject_(pcOutDC, pcOutOld)
      DeleteObject_(pcOutBmp)
    EndIf
    bi\bmiHeader\biSize = SizeOf(BITMAPINFOHEADER)
    bi\bmiHeader\biWidth = W
    bi\bmiHeader\biHeight = -H
    bi\bmiHeader\biPlanes = 1
    bi\bmiHeader\biBitCount = 24
    pcOutBmp = CreateDIBSection_(pcOutDC, @bi, #DIB_RGB_COLORS, @*pcOutBits, 0, 0)
    pcOutOld = SelectObject_(pcOutDC, pcOutBmp)
    pcOutW = W : pcOutH = H
  EndIf
  If pcCapBmp = 0 Or pcOutBmp = 0 Or *pcOutBits = 0
    ProcedureReturn #False
  EndIf
  If pcPrintWin(*win\hwnd, pcCapDC, 2) = 0   ; 2 = everything, including what the graphics card draws
    ProcedureReturn #False
  EndIf
  pcFitInside(s\right - s\left, s\bottom - s\top, W, H, @d)
  PatBlt_(pcOutDC, 0, 0, W, H, #BLACKNESS)
  SetStretchBltMode_(pcOutDC, 4)           ; averages pixels
  SetBrushOrgEx_(pcOutDC, 0, 0, 0)
  StretchBlt_(pcOutDC, d\left, d\top, d\right - d\left, d\bottom - d\top, pcCapDC, s\left, s\top, s\right - s\left, s\bottom - s\top, #SRCCOPY)
  GdiFlush_()
  CopyMemory(*pcOutBits, *bgr, W * H * 3)
  ProcedureReturn #True
EndProcedure

; =============================================================================
;  What PPTCam calls
; =============================================================================
Procedure pcLoad()
  Protected lib, dpi.PcDpiContextProto, coInit.PcCoInitProto
  lib = OpenLibrary(#PB_Any, "d3d11.dll")
  If lib
    pcCreateDevice = GetFunction(lib, "D3D11CreateDevice")
    pcMakeRtDevice = GetFunction(lib, "CreateDirect3D11DeviceFromDXGIDevice")
  EndIf
  lib = OpenLibrary(#PB_Any, "d3dcompiler_47.dll")
  If lib
    pcCompile = GetFunction(lib, "D3DCompile")
  EndIf
  lib = OpenLibrary(#PB_Any, "combase.dll")
  If lib
    pcRoGetFactory = GetFunction(lib, "RoGetActivationFactory")
    pcCreateStr    = GetFunction(lib, "WindowsCreateString")
    pcDeleteStr    = GetFunction(lib, "WindowsDeleteString")
  EndIf
  lib = OpenLibrary(#PB_Any, "dwmapi.dll")
  If lib
    pcDwmGet = GetFunction(lib, "DwmGetWindowAttribute")
  EndIf
  lib = OpenLibrary(#PB_Any, "user32.dll")
  If lib
    pcPrintWin = GetFunction(lib, "PrintWindow")
    dpi = GetFunction(lib, "SetThreadDpiAwarenessContext")
    If dpi
      dpi(-4)                              ; real pixels, on every screen
    EndIf
  EndIf
  lib = OpenLibrary(#PB_Any, "ole32.dll")
  If lib
    coInit = GetFunction(lib, "CoInitializeEx")
    If coInit
      coInit(0, 0)
    EndIf
  EndIf
EndProcedure

Procedure.i pcAllBlack(*picture, size)
  Protected *p.Ascii = *picture, *end = *picture + size
  While *p < *end
    If *p\a > 12
      ProcedureReturn #False
    EndIf
    *p + 97
  Wend
  ProcedureReturn #True
EndProcedure

; Copies the slide into a top-down 24-bit W x H picture.
;   1 = new picture   2 = new picture, but all black   0 = nothing new yet   -1 = couldn't capture
Procedure.i pcGrab(hwnd.i, pane.i, scroll.i, aspect.d, W, H, *out, waitMs)
  Protected window.PcWindow, stopAt.q, t1.q, t2.q, freq.q
  If pcReady = #False
    pcReady = #True
    pcLoad()
  EndIf
  If pcFast = #False
    timeBeginPeriod_(1)
    pcFast = #True
  EndIf
  window\hwnd = hwnd : window\pane = pane : window\scroll = scroll : window\aspect = aspect
  If hwnd <> pcCur
    pcStopCapture()
    pcCur = hwnd
    pcRetry = 0
  EndIf
  If pcRestartAt And ElapsedMilliseconds() >= pcRestartAt
    pcStopCapture()                        ; the size changed and no picture followed. A fresh start always gives one.
    pcRetry = 0
  EndIf
  If pcCapSession = 0 And ElapsedMilliseconds() >= pcRetry
    pcHr = pcStartCapture(hwnd)
    pcRetry = ElapsedMilliseconds() + 5000
    If pcDeviceLost(pcHr)
      pcShutdown()
    EndIf
  EndIf

  QueryPerformanceFrequency_(@freq)
  If pcCapSession
    pcMethodNow = 1
    stopAt = ElapsedMilliseconds() + waitMs
    Repeat
      QueryPerformanceCounter_(@t1)
      If pcPoll()
        Break
      EndIf
      If ElapsedMilliseconds() >= stopAt
        ProcedureReturn 0
      EndIf
      Delay(1)
    ForEver
    pcHr = pcRender(@window, W, H, *out)
    If pcHr < 0
      If pcDeviceLost(pcHr)
        pcShutdown()
        pcRetry = 0
      EndIf
      ProcedureReturn -1
    EndIf
  Else
    pcMethodNow = 2
    QueryPerformanceCounter_(@t1)
    If pcGrabBackup(@window, W, H, *out) = #False
      ProcedureReturn -1
    EndIf
  EndIf
  QueryPerformanceCounter_(@t2)
  pcRenderMs = (t2 - t1) * 1000.0 / freq
  If pcAllBlack(*out, W * H * 3)
    ProcedureReturn 2
  EndIf
  ProcedureReturn 1
EndProcedure

Procedure pcStop()
  pcStopCapture()
  pcCur = 0
  pcMethodNow = 0
  If pcFast
    timeEndPeriod_(1)
    pcFast = #False
  EndIf
EndProcedure

Procedure.i pcMethod()                     ; 0 = idle, 1 = new method, 2 = backup method
  ProcedureReturn pcMethodNow
EndProcedure

Procedure.s pcReport()
  Protected where$
  Select pcStepNow
    Case #PcStepDevice      : where$ = "D3D11CreateDevice"
    Case #PcStepShader      : where$ = "shader"
    Case #PcStepRtDevice    : where$ = "CreateDirect3D11DeviceFromDXGIDevice"
    Case #PcStepItemFactory : where$ = "GraphicsCaptureItem factory"
    Case #PcStepItem        : where$ = "CreateForWindow"
    Case #PcStepPoolFactory : where$ = "frame pool factory"
    Case #PcStepPool        : where$ = "CreateFreeThreaded"
    Case #PcStepSession     : where$ = "CreateCaptureSession"
    Case #PcStepStart       : where$ = "StartCapture"
    Case #PcStepRunning     : where$ = "running"
    Case #PcStepRender      : where$ = "render"
  EndSelect
  ProcedureReturn "capture: " + where$ + ", result 0x" + RSet(Hex(pcHr, #PB_Long), 8, "0") +
                  ", border off " + Str(pcBorderOff) + ", pointer off " + Str(pcCursorOff)
EndProcedure

Procedure.i pcReadTime(root.i, name$, value$, *time.Quad)
  Protected key.i, size.l = 8, type.l, ok
  If RegOpenKeyEx_(root, name$, 0, #KEY_READ, @key) = #ERROR_SUCCESS
    ok = Bool(RegQueryValueEx_(key, value$, 0, @type, *time, @size) = #ERROR_SUCCESS)
    RegCloseKey_(key)
  EndIf
  ProcedureReturn ok
EndProcedure

; Names of programs, other than PowerPoint, that Windows says are using a real webcam right now ("" if none)
Procedure.s pcWebcamUsers()
  Protected root$ = "Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam"
  Protected pass, key.i, i, name$, result$, started.q, stopped.q, *name, length.l
  *name = AllocateMemory(1026)
  For pass = 1 To 2
    If RegOpenKeyEx_(#HKEY_CURRENT_USER, root$, 0, #KEY_READ, @key) = #ERROR_SUCCESS
      i = 0
      Repeat
        length = 512
        If RegEnumKeyEx_(key, i, *name, @length, 0, 0, 0, 0) <> #ERROR_SUCCESS
          Break
        EndIf
        i + 1
        name$ = PeekS(*name)
        started = 0 : stopped = 1
        If pcReadTime(key, name$, "LastUsedTimeStart", @started) = 0 Or pcReadTime(key, name$, "LastUsedTimeStop", @stopped) = 0
          Continue
        EndIf
        If started = 0 Or stopped <> 0
          Continue                         ; finished using it
        EndIf
        If FindString(name$, "#")          ; a program's path, with # for \
          name$ = StringField(name$, CountString(name$, "#") + 1, "#")
          If Len(name$) > 4 And LCase(Right(name$, 4)) = ".exe"
            name$ = Left(name$, Len(name$) - 4)
          EndIf
        ElseIf FindString(name$, "_")      ; an app from the Store
          name$ = StringField(name$, 1, "_")
        EndIf
        If LCase(name$) = "powerpnt"
          Continue
        EndIf
        If FindString(name$, "MSTeams") Or LCase(name$) = "ms-teams"
          name$ = "Teams"
        ElseIf name$ = "msedge"
          name$ = "Edge"
        ElseIf name$ = "chrome"
          name$ = "Chrome"
        EndIf
        If name$ <> "" And FindString(result$, name$) = 0
          If result$ <> "" : result$ + " and " : EndIf
          result$ + name$
        EndIf
      ForEver
      RegCloseKey_(key)
    EndIf
    root$ + "\NonPackaged"
  Next
  FreeMemory(*name)
  ProcedureReturn result$
EndProcedure
