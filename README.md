# prototype

<p align="center">
    <em>A Windows desktop interface for windows and virtual workspaces.</em>
</p>

<p align="center">
    <a href="build.zig.zon"><img alt="zig" src="https://img.shields.io/badge/zig-0.17.1%2B-blue.svg?style=flat-square"></a>
    <a href="build.zig"><img alt="platform" src="https://img.shields.io/badge/platform-windows-blue.svg?style=flat-square"></a>
    <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square"></a>
</p>

<br>

prototype enumerates the top-level windows and moves them between up to eight workspaces. Only the windows of the active workspace are displayed. The interface is rendered with DirectX 11, and the windows are managed through the Win32 API. The project is an early step toward a window tiling manager.
