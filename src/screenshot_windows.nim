
import image
type
  Screenshot* = object
    image*: PixelImage

type
  HDC = pointer
  HBITMAP = pointer

  BitmapInfoHeader = object
    biSize: uint32
    biWidth: int32
    biHeight: int32
    biPlanes: uint16
    biBitCount: uint16
    biCompression: uint32
    biSizeImage: uint32
    biXPelsPerMeter: int32
    biYPelsPerMeter: int32
    biClrUsed: uint32
    biClrImportant: uint32

  RgbQuad = object
    rgbBlue: uint8
    rgbGreen: uint8
    rgbRed: uint8
    rgbReserved: uint8

  BitmapInfo = object
    bmiHeader: BitmapInfoHeader
    bmiColors: array[1, RgbQuad]

proc GetDC(hwnd: pointer): HDC
  {.stdcall, importc, dynlib: "user32.dll".}

proc SetWindowDisplayAffinity*(
    hwnd: pointer,
    affinity: uint32
  ): int32
    {.stdcall, importc, dynlib: "user32.dll".}
    
proc ReleaseDC(hwnd: pointer, hdc: HDC): int32
  {.stdcall, importc, dynlib: "user32.dll".}

proc GetSystemMetrics(index: int32): int32
  {.stdcall, importc, dynlib: "user32.dll".}

proc CreateCompatibleDC(hdc: HDC): HDC
  {.stdcall, importc, dynlib: "gdi32.dll".}

proc CreateCompatibleBitmap(hdc: HDC, width, height: int32): HBITMAP
  {.stdcall, importc, dynlib: "gdi32.dll".}

proc SelectObject(hdc: HDC, obj: pointer): pointer
  {.stdcall, importc, dynlib: "gdi32.dll".}

proc BitBlt(
  dest: HDC,
  x, y, width, height: int32,
  src: HDC,
  srcX, srcY: int32,
  rasterOp: uint32
): int32 {.stdcall, importc, dynlib: "gdi32.dll".}

proc GetDIBits(
  hdc: HDC,
  bitmap: HBITMAP,
  start, lines: uint32,
  bits: pointer,
  info: ptr BitmapInfo,
  usage: uint32
): int32 {.stdcall, importc, dynlib: "gdi32.dll".}

proc DeleteObject(obj: pointer): int32
  {.stdcall, importc, dynlib: "gdi32.dll".}

proc DeleteDC(hdc: HDC): int32
  {.stdcall, importc, dynlib: "gdi32.dll".}

const
  SM_CXSCREEN = 0'i32
  SM_CYSCREEN = 1'i32
  SRCCOPY = 0x00CC0020'u32
  BI_RGB = 0'u32
  DIB_RGB_COLORS = 0'u32

proc captureDesktop*(): PixelImage =
  let width = GetSystemMetrics(SM_CXSCREEN)
  let height = GetSystemMetrics(SM_CYSCREEN)

  if width <= 0 or height <= 0:
    raise newException(OSError, "Could not determine desktop dimensions")

  let screenDC = GetDC(nil)
  if screenDC == nil:
    raise newException(OSError, "GetDC failed")

  defer: discard ReleaseDC(nil, screenDC)

  let memoryDC = CreateCompatibleDC(screenDC)
  if memoryDC == nil:
    raise newException(OSError, "CreateCompatibleDC failed")

  defer: discard DeleteDC(memoryDC)

  let bitmap = CreateCompatibleBitmap(screenDC, width, height)
  if bitmap == nil:
    raise newException(OSError, "CreateCompatibleBitmap failed")

  defer: discard DeleteObject(bitmap)

  let previousBitmap = SelectObject(memoryDC, bitmap)
  if previousBitmap == nil:
    raise newException(OSError, "SelectObject failed")

  if BitBlt(
    memoryDC, 0, 0, width, height,
    screenDC, 0, 0, SRCCOPY
  ) == 0:
    discard SelectObject(memoryDC, previousBitmap)
    raise newException(OSError, "BitBlt failed")

  discard SelectObject(memoryDC, previousBitmap)

  result = initPixelImage(width, height)

  var info: BitmapInfo
  info.bmiHeader.biSize = uint32(sizeof(BitmapInfoHeader))
  info.bmiHeader.biWidth = width
  info.bmiHeader.biHeight = -height
  info.bmiHeader.biPlanes = 1
  info.bmiHeader.biBitCount = 32
  info.bmiHeader.biCompression = BI_RGB

  let lines = GetDIBits(
    memoryDC,
    bitmap,
    0,
    uint32(height),
    addr result.data[0],
    addr info,
    DIB_RGB_COLORS
  )

  if lines != height:
    raise newException(OSError, "GetDIBits failed")

proc saveToPPM*(image: PixelImage, filePath: string) =
  var file = open(filePath, fmWrite)
  defer: file.close()

  file.writeLine("P6")
  file.writeLine($image.width & " " & $image.height)
  file.writeLine("255")

  for i in countup(0, image.data.len - 4, 4):
    file.write(char(image.data[i + 2]))
    file.write(char(image.data[i + 1]))
    file.write(char(image.data[i]))

proc newScreenshot*(): Screenshot =
  result.image = captureDesktop()

proc refresh*(screenshot: var Screenshot) =
  screenshot.image = captureDesktop()

proc destroy*(screenshot: var Screenshot) =
  screenshot.image.data.setLen(0)
  screenshot.image.width = 0
  screenshot.image.height = 0
