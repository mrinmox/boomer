
import config
import la
import image

const VELOCITY_THRESHOLD = 15.0

type
  Mouse* = object
    curr*: Vec2f
    prev*: Vec2f
    drag*: bool

  Camera* = object
    position*: Vec2f
    velocity*: Vec2f
    scale*: float32
    deltaScale*: float
    scalePivot*: Vec2f

proc world*(camera: Camera, v: Vec2f): Vec2f =
  v / camera.scale

proc update*(
  camera: var Camera,
  config: Config,
  dt: float,
  mouse: Mouse,
  image: PixelImage,
  windowSize: Vec2f
) =
  # Cursor-anchored zoom
  if abs(camera.deltaScale) > 0.5 and camera.scale > 0.0'f32:

    let oldScale = camera.scale

    # Calculate the new zoom level
    let newScale = max(
      oldScale + float32(camera.deltaScale * dt),
      float32(config.min_scale)
    )

    # Calculate the cursor position relative to the window centre
    let pivot = camera.scalePivot - (windowSize * 0.5'f32)

    # Adjust camera position to preserve the point under the cursor
    camera.position += pivot * (
      (1.0'f32 / oldScale) - (1.0'f32 / newScale)
    )

    camera.scale = newScale

    # Gradually reduce zoom velocity
    camera.deltaScale -= camera.deltaScale * dt * config.scale_friction

  if not mouse.drag and (camera.velocity.length > VELOCITY_THRESHOLD):
    camera.position += camera.velocity * dt
    camera.velocity -= camera.velocity * dt * config.dragFriction

proc constrainToImage*(
      camera: var Camera,
      image: PixelImage,
      windowSize: Vec2f
    ) =
      ## Keep the captured desktop covering the viewport.
      ## Centre the image if it is smaller than the viewport.
    
      if image.width <= 0 or image.height <= 0 or camera.scale <= 0.0'f32:
        return
    
      let scale = camera.scale
      let imageWidth = float32(image.width)
      let imageHeight = float32(image.height)
    
      # Horizontal boundaries
      if imageWidth * scale <= windowSize.x:
        camera.position.x = 0.0'f32
        camera.velocity.x = 0.0'f32
      else:
        let minX = (windowSize.x - imageWidth * scale) / (2.0'f32 * scale)
        let maxX = (imageWidth * scale - windowSize.x) / (2.0'f32 * scale)
    
        let oldX = camera.position.x
        camera.position.x = min(max(camera.position.x, minX), maxX)
    
        if camera.position.x != oldX:
          camera.velocity.x = 0.0'f32
    
      # Vertical boundaries
      if imageHeight * scale <= windowSize.y:
        camera.position.y = 0.0'f32
        camera.velocity.y = 0.0'f32
      else:
        let minY = (windowSize.y - imageHeight * scale) / (2.0'f32 * scale)
        let maxY = (imageHeight * scale - windowSize.y) / (2.0'f32 * scale)
    
        let oldY = camera.position.y
        camera.position.y = min(max(camera.position.y, minY), maxY)
    
        if camera.position.y != oldY:
          camera.velocity.y = 0.0'f32    
