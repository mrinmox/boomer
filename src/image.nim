
type
  PixelImage* = object
    width*: int
    height*: int
    data*: seq[uint8]

proc initPixelImage*(width, height: int): PixelImage =
  result.width = width
  result.height = height
  result.data = newSeq[uint8](width * height * 4)

proc pixelData*(image: PixelImage): pointer =
  if image.data.len == 0:
    return nil

  result = unsafeAddr image.data[0]
