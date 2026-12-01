# PencilOverlay

A lightweight native macOS menu-bar screen-annotation and highlighter app built to pair with **Apple Sidecar** and **Apple Pencil**.

## Features

- **Auto: Pencil Mode:** Your Mac trackpad, mouse, and keyboard pass through to scroll and click underlying apps, while Apple Pencil input via Sidecar automatically activates drawing and highlighting.
- **Highlighter, Pen & Eraser:** Single-pass semi-transparent highlighter (no double-darkening on overlapping strokes), pressure-sensitive pen, and clean layer eraser.
- **6 Color Swatches:** Yellow, Pink, Green, Blue, Red, and Black.
- **Floating HUD Toolbar:** Draggable toolbar with **Undo**, **Clear All** (`⌘⇧X`), **Copy Screenshot** to clipboard, and **Quit** (`⌘⇧Q` or red `✕` button).
- **Menu Bar Controls:** Toggle between **Auto / Draw / Mac Control** (`⌘⇧A`), switch **Second Screen Only** (for Extend mode), or quit.

## Build from Source

Requires macOS with Xcode Command Line Tools (`clang`).

```bash
./build.sh
open PencilOverlay.app
```

## Permissions

On first launch, grant **Accessibility** permission in **System Settings > Privacy & Security > Accessibility** so **Auto: Pencil** mode can distinguish Apple Pencil input from Mac trackpad/mouse events.
