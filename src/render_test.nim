
import nimgl/glfw
import nimgl/opengl
import nimgl/glfw/native
import screenshot_windows
import image
import navigation
import la
import config

const
  VertexShaderSource = """
  #version 130

  in vec2 aPos;
  in vec2 aTexCoord;

  out vec2 texcoord;

  uniform vec2 cameraPos;
  uniform float cameraScale;
  uniform vec2 windowSize;
  uniform vec2 screenshotSize;

  vec2 to_world(vec2 v) {
      vec2 ratio = vec2(
          windowSize.x / screenshotSize.x / cameraScale,
          windowSize.y / screenshotSize.y / cameraScale
      );

      return vec2(
          (v.x / screenshotSize.x * 2.0 - 1.0) / ratio.x,
          (v.y / screenshotSize.y * 2.0 - 1.0) / ratio.y
      );
  }

  void main() {
      gl_Position = vec4(
          to_world(aPos - cameraPos * vec2(1.0, -1.0)),
          0.0,
          1.0
      );

      texcoord = aTexCoord;
  }


"""

  FragmentShaderSource = """
#version 130

in vec2 texcoord;
out vec4 color;

uniform sampler2D tex;
uniform vec2 cursorPos;
uniform vec2 windowSize;
uniform float flShadow;
uniform float flRadius;
uniform float cameraScale;
uniform bool mirror;

void main() {
    vec2 cursor = vec2(
        cursorPos.x,
        windowSize.y - cursorPos.y
    );

    float distanceFromCursor =
        distance(cursor, gl_FragCoord.xy);

    float radius = flRadius * cameraScale;

    float shadow = distanceFromCursor < radius
        ? 0.0
        : flShadow;


    vec2 effectiveTexcoord = texcoord;

    if (mirror) {
        effectiveTexcoord.x = 1.0 - effectiveTexcoord.x;
    }
    color = mix(
        texture(tex, effectiveTexcoord),
        vec4(0.0, 0.0, 0.0, 0.0),
        shadow
    );
}
"""

proc compileShader(source: string, shaderType: GLenum): GLuint =
  result = glCreateShader(shaderType)

  var shaderSource = source.cstring
  glShaderSource(result, 1, addr shaderSource, nil)
  glCompileShader(result)

  var success: GLint
  glGetShaderiv(result, GL_COMPILE_STATUS, addr success)

  if success == 0:
    var infoLog = newString(512)
    glGetShaderInfoLog(result, 512, nil, infoLog.cstring)
    echo "Shader compilation failed:"
    echo infoLog
    quit(1)

proc createProgram(): GLuint =
  let vertexShader = compileShader(
    VertexShaderSource,
    GL_VERTEX_SHADER
  )

  let fragmentShader = compileShader(
    FragmentShaderSource,
    GL_FRAGMENT_SHADER
  )

  result = glCreateProgram()

  glAttachShader(result, vertexShader)
  glAttachShader(result, fragmentShader)

  glBindAttribLocation(result, 0'u32, "aPos")
  glBindAttribLocation(result, 1'u32, "aTexCoord")

  glLinkProgram(result)

  glDeleteShader(vertexShader)
  glDeleteShader(fragmentShader)

  var success: GLint
  glGetProgramiv(result, GL_LINK_STATUS, addr success)

  if success == 0:
    var infoLog = newString(512)
    glGetProgramInfoLog(result, 512, nil, infoLog.cstring)
    echo "Shader linking failed:"
    echo infoLog
    quit(1)

  echo "Shader program linked successfully."

var camera: Camera

var mirrorEnabled = false
var mWasPressed = false
var flashlightEnabled = true
var fWasPressed = false
var flashlightRadius = 150.0'f32
var plusWasPressed = false
var minusWasPressed = false

var cursorPosition = vec2(
  500.0'f32,
  350.0'f32
)

var previousCursorPosition = cursorPosition

proc scrollCallback(
  window: GLFWWindow,
  xOffset: float64,
  yOffset: float64
) {.cdecl.} =
  discard window
  discard xOffset

  camera.scalePivot = cursorPosition

  camera.deltaScale += float(yOffset) * 2.0

proc cursorPositionCallback(
    window: GLFWWindow,
    xpos: float64,
    ypos: float64
  ) {.cdecl.} =
    discard window

    cursorPosition = vec2(
      float32(xpos),
      float32(ypos)
    )

proc framebufferSizeCallback(
      window: GLFWWindow,
      width: int32,
      height: int32
    ) {.cdecl.} =
      discard window

      glViewport(
        0,
        0,
        GLsizei(width),
        GLsizei(height)
      )

proc main() =
  # Initialize GLFW
  if not glfwInit():
    quit("GLFW initialization failed")

  defer:
    glfwTerminate()

  glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, 3)
  glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, 3)

  let window = glfwCreateWindow(
    1000,
    700,
    "Boomer - Windows Renderer",
    nil,
    nil
  )

  if window == nil:
    quit("Window creation failed")

  makeContextCurrent(window)


  discard setFramebufferSizeCallback(
    window,
    framebufferSizeCallback
  )


  var framebufferWidth, framebufferHeight: int32

  getFramebufferSize(
    window,
    addr framebufferWidth,
    addr framebufferHeight
  )


  let hwnd = getWin32Window(window)

  if SetWindowDisplayAffinity(hwnd, 0x00000011'u32) == 0:
    echo "Warning: Could not exclude Boomer from screen capture."
  else:
    echo "Boomer excluded from screen capture."

  discard setScrollCallback(window, scrollCallback)

  discard setCursorPosCallback(
    window,
    cursorPositionCallback
  )

  # Initialize OpenGL
  if not glInit():
    quit("OpenGL initialization failed")

  echo "OpenGL initialized successfully."

  glViewport(
    0,
    0,
    GLsizei(framebufferWidth),
    GLsizei(framebufferHeight)
  )

  camera = Camera(
    position: vec2(0.0'f32, 0.0'f32),
    velocity: vec2(0.0'f32, 0.0'f32),
    scale: 1.0'f32,
    deltaScale: 0.0,
    scalePivot: vec2(500.0'f32, 350.0'f32)
  )

  # Capture Windows desktop
  var screenshot = newScreenshot()
  defer:
    screenshot.destroy()

  echo "Captured desktop: ",
       screenshot.image.width, " x ",
       screenshot.image.height

  # Create shader program
  let program = createProgram()

  # Fullscreen quad
  # Each vertex contains:
  # X, Y, U, V

  let w = GLfloat(screenshot.image.width)
  let h = GLfloat(screenshot.image.height)

  var vertices: array[16, GLfloat] = [
    0'f32, 0'f32, 0'f32, 1'f32,
    w,    0'f32, 1'f32, 1'f32,
    w,    h,    1'f32, 0'f32,
    0'f32, h,    0'f32, 0'f32
  ]

  let indices: array[6, GLuint] = [
    0'u32, 1'u32, 2'u32,
    2'u32, 3'u32, 0'u32
  ]

  # Generate VAO, VBO and EBO
  var vao, vbo, ebo: GLuint

  glGenVertexArrays(1, addr vao)
  glGenBuffers(1, addr vbo)
  glGenBuffers(1, addr ebo)

  glBindVertexArray(vao)

  # Upload vertex data
  glBindBuffer(GL_ARRAY_BUFFER, vbo)

  glBufferData(
    GL_ARRAY_BUFFER,
    vertices.len * sizeof(GLfloat),
    unsafeAddr vertices[0],
    GL_STATIC_DRAW
  )

  # Upload index data
  glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, ebo)

  glBufferData(
    GL_ELEMENT_ARRAY_BUFFER,
    indices.len * sizeof(GLuint),
    unsafeAddr indices[0],
    GL_STATIC_DRAW
  )

  # Vertex position attribute
  glVertexAttribPointer(
    0'u32,
    2'i32,
    GLenum(0x1406),
    GLboolean(0),
    GLsizei(4 * sizeof(GLfloat)),
    nil
  )

  glEnableVertexAttribArray(0'u32)

  # Texture coordinate attribute
  glVertexAttribPointer(
    1'u32,
    2'i32,
    GLenum(0x1406),
    GLboolean(0),
    GLsizei(4 * sizeof(GLfloat)),
    cast[pointer](2 * sizeof(GLfloat))
  )

  glEnableVertexAttribArray(1'u32)

  # Create screenshot texture
  var texture: GLuint

  glGenTextures(1, addr texture)
  glBindTexture(GL_TEXTURE_2D, texture)

  glTexParameteri(
    GL_TEXTURE_2D,
    GL_TEXTURE_MIN_FILTER,
    0x2601'i32
  )

  glTexParameteri(
    GL_TEXTURE_2D,
    GL_TEXTURE_MAG_FILTER,
    0x2601'i32
  )

  glTexParameteri(
    GL_TEXTURE_2D,
    GL_TEXTURE_WRAP_S,
    0x812F'i32
  )

  glTexParameteri(
    GL_TEXTURE_2D,
    GL_TEXTURE_WRAP_T,
    0x812F'i32
  )

  glPixelStorei(GL_UNPACK_ALIGNMENT, 1)

  # Upload BGRA screenshot pixels to GPU
  glTexImage2D(
    GL_TEXTURE_2D,
    0,
    GLint(GL_RGBA),
    GLsizei(screenshot.image.width),
    GLsizei(screenshot.image.height),
    0,
    GL_BGRA,
    GL_UNSIGNED_BYTE,
    screenshot.image.pixelData()
  )

  echo "Screenshot uploaded to OpenGL texture."

  # Configure shader
  glUseProgram(program)

  let windowSizeLocation =
    glGetUniformLocation(program, "windowSize")

  let screenshotSizeLocation =
    glGetUniformLocation(program, "screenshotSize")

  let textureLocation = glGetUniformLocation(program, "tex")
  glUniform1i(textureLocation, 0)

  # Get camera uniform locations
  let cameraPosLocation = glGetUniformLocation(program, "cameraPos")
  let cameraScaleLocation = glGetUniformLocation(program, "cameraScale")

  # Get flashlight uniform locations
  let cursorPosLocation = glGetUniformLocation(program, "cursorPos")
  let flShadowLocation = glGetUniformLocation(program, "flShadow")
  let flRadiusLocation = glGetUniformLocation(program, "flRadius")
  let mirrorLocation = glGetUniformLocation(program, "mirror")

  var captureFrame = 0

  var textureWidth = screenshot.image.width
  var textureHeight = screenshot.image.height
  # Rendering loop
  while not windowShouldClose(window):

    glClearColor(
      0.1'f32,
      0.1'f32,
      0.1'f32,
      1.0'f32
    )

    glClear(GL_COLOR_BUFFER_BIT)

    let mIsPressed =
      getKey(window, GLFWKey(77)) == GLFW_PRESS

    if mIsPressed and not mWasPressed:
      mirrorEnabled = not mirrorEnabled

    mWasPressed = mIsPressed

    let fIsPressed =
      getKey(window, GLFWKey(70)) == GLFW_PRESS

    if fIsPressed and not fWasPressed:
      flashlightEnabled = not flashlightEnabled

    fWasPressed = fIsPressed

    let plusIsPressed =
      getKey(window, GLFWKey(61)) == GLFW_PRESS

    if plusIsPressed and not plusWasPressed:
      flashlightRadius = min(flashlightRadius + 20.0'f32, 600.0'f32)

    plusWasPressed = plusIsPressed

    let minusIsPressed =
      getKey(window, GLFWKey(45)) == GLFW_PRESS

    if minusIsPressed and not minusWasPressed:
      flashlightRadius = max(flashlightRadius - 20.0'f32, 30.0'f32)

    minusWasPressed = minusIsPressed

    # Refresh desktop capture every 6 frames
    captureFrame += 1

    if captureFrame >= 6:
      screenshot.refresh()

      glBindTexture(GL_TEXTURE_2D, texture)

      if screenshot.image.width != textureWidth or
         screenshot.image.height != textureHeight:

        textureWidth = screenshot.image.width
        textureHeight = screenshot.image.height

        # Update fullscreen-quad coordinates for the new desktop dimensions
        let newWidth = GLfloat(textureWidth)
        let newHeight = GLfloat(textureHeight)
        vertices[4] = newWidth
        vertices[8] = newWidth
        vertices[9] = newHeight
        vertices[13] = newHeight

        glBindBuffer(GL_ARRAY_BUFFER, vbo)
        glBufferData(
          GL_ARRAY_BUFFER,
          vertices.len * sizeof(GLfloat),
          unsafeAddr vertices[0],
          GL_STATIC_DRAW
        )

        # Reallocate texture for the new desktop resolution
        glTexImage2D(
          GL_TEXTURE_2D,
          0,
          GLint(GL_RGBA),
          GLsizei(textureWidth),
          GLsizei(textureHeight),
          0,
          GL_BGRA,
          GL_UNSIGNED_BYTE,
          screenshot.image.pixelData()
        )

        echo "Desktop resolution changed: ",
          textureWidth, " x ", textureHeight

      else:
        # Update existing texture
        glTexSubImage2D(
          GL_TEXTURE_2D,
          0,
          0,
          0,
          GLsizei(textureWidth),
          GLsizei(textureHeight),
          GL_BGRA,
          GL_UNSIGNED_BYTE,
          screenshot.image.pixelData()
        )

      captureFrame = 0

    # Update camera
    let dt = 1.0 / 60.0

    let isDragging =
      getMouseButton(window, GLFWMouseButton(0)) == GLFW_PRESS

    let mouse = Mouse(
      curr: cursorPosition,
      prev: previousCursorPosition,
      drag: isDragging
    )

    if isDragging:
      let dx = previousCursorPosition.x - cursorPosition.x
      let dy = cursorPosition.y - previousCursorPosition.y

      camera.position += vec2(
        dx / camera.scale,
        dy / camera.scale
      )

    # Get current framebuffer dimensions
    getFramebufferSize(
      window,
      addr framebufferWidth,
      addr framebufferHeight
    )

    let currentWindowSize = vec2(
      float32(framebufferWidth),
      float32(framebufferHeight)
    )

    # Calculate minimum zoom to fit the entire desktop
    let minScale = min(
      float(framebufferWidth) / float(screenshot.image.width),
      float(framebufferHeight) / float(screenshot.image.height)
    )

    # Apply the minimum immediately if the window or desktop size changes
    camera.scale = max(camera.scale, float32(minScale))

    var currentConfig = defaultConfig
    currentConfig.min_scale = minScale

    # Update camera
    camera.update(
      currentConfig,
      dt,
      mouse,
      screenshot.image,
      currentWindowSize
    )

       # Apply desktop boundaries
    camera.constrainToImage(
      screenshot.image,
      currentWindowSize
    )

    previousCursorPosition = cursorPosition

    glUniform1i(
      mirrorLocation,
      if mirrorEnabled: 1'i32 else: 0'i32
    )

    # Original Boomer camera uniforms
    glUniform2f(
      cameraPosLocation,
      camera.position.x,
      camera.position.y
    )

    glUniform1f(
      cameraScaleLocation,
      camera.scale
    )

    # Flashlight uniforms
    glUniform2f(
      cursorPosLocation,
      cursorPosition.x,
      cursorPosition.y
    )

    glUniform1f(
      flShadowLocation,
      if flashlightEnabled: 0.65'f32 else: 0.0'f32
    )

    glUniform1f(
      flRadiusLocation,
      flashlightRadius
    )

    glUniform2f(
      windowSizeLocation,
      GLfloat(framebufferWidth),
      GLfloat(framebufferHeight)
    )

    glUniform2f(
      screenshotSizeLocation,
      GLfloat(screenshot.image.width),
      GLfloat(screenshot.image.height)
    )

    # Activate texture unit 0
    glActiveTexture(GL_TEXTURE0)
    glBindTexture(GL_TEXTURE_2D, texture)

    # Draw fullscreen quad
    glBindVertexArray(vao)

    glDrawElements(
      GL_TRIANGLES,
      6'i32,
      GL_UNSIGNED_INT,
      nil
    )

    swapBuffers(window)
    glfwPollEvents()


  # Cleanup OpenGL resources
  glDeleteTextures(1, addr texture)

  glDeleteBuffers(1, addr vbo)
  glDeleteBuffers(1, addr ebo)

  glDeleteVertexArrays(1, addr vao)

  glDeleteProgram(program)

  destroyWindow(window)

  echo "Boomer renderer closed."

main()
