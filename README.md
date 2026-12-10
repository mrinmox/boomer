
## Windows Port

A native Windows port of Boomer is being developed using Nim, GLFW, OpenGL and Win32 GDI.

### Features

- Native Windows desktop capture using Win32 GDI.
- Real-time desktop magnification.
- Cursor-anchored zoom.
- Mouse panning with inertial movement.
- Flashlight and mirror modes.
- Dynamic window resizing.
- Desktop boundary constraints.

### Building on Windows

Requirements:
- Nim 2.4.2 or compatible version
- GLFW
- OpenGL support

Build the application from the project directory:

```powershell
nim c -d:release --opt:speed --out:dist/boomer.exe .\src\render_test.nim
```

Run:

```powershell
.\dist\boomer.exe
```

Original project: https://github.com/tsoding/boomer

Windows port: https://github.com/mrinmox/boomer/tree/windows-native-port
