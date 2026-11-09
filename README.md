# Boxes

Moving labels for a Zebra ZP 450 (4 × 6 in thermal labels). Every box gets a
number, a room, and a list of what's inside, and the label you edit on screen
is the label that prints.

## Using it

- Type the room in the black band, press Return, list what's inside (one thing per line).
- **⌘P** prints, then **⌘N** starts the next box in the same room.
- **Pack** and **Find** (⌘1 / ⌘2, top of the window) switch between writing labels and looking things up.
  **New Box** sits at the top of the Pack list and says which box is next.
- **Find** shows every room, box and what's inside, like a wall of small labels. Pick a room on the
  left, or type: "coffee" → Box 7, Kitchen, with the coffee maker highlighted. **⌘F** jumps straight
  there. Double-click a box (or **Edit**) to open its label in Pack.
- **⇧⌘P** prints every label that isn't on a box yet. **⌥⌘P** prints with the system dialog.
- **×1 ⌄** on the Print button sets how many labels each box gets (say, top and side).
  It's remembered for every label, and a box's copies come out together.
- **+ Add Room** adds your own rooms, like Laundry Room. Right-click one you added to remove it.
- Boxes save as you type, to `~/Library/Application Support/Boxes/boxes.json`.

## Printer setup (once)

Add the Zebra in **System Settings › Printers & Scanners** using the driver
**Zebra EPL2 Label Printer** (or **Zebra ZPL Label Printer** if labels come out
blank). Boxes finds it automatically and always prints on the driver's 4 × 6
paper, even though the driver defaults to 4 × 5.

## Building

No Xcode needed, just the Command Line Tools:

```sh
scripts/build.sh            # release → build/Boxes.app
scripts/build.sh test       # run the checks in Sources/BoxesChecks
scripts/build.sh debug      # debug build with a self-driving UI test:
build/debug/Boxes.app/Contents/MacOS/Boxes -selfTest /tmp/out -dataPath /tmp/out/boxes.json
scripts/make-icon.sh        # redraw the app icon
```

`Package.swift` describes the same targets for Xcode or a working SwiftPM.

## Layout

- `Sources/BoxesKit`: the model, the label design (`LabelView`, `LabelSpec`), and printing.
- `Sources/Boxes`: the app: the cardboard stage, sidebar, editors, menus.
- `Sources/BoxesChecks`: plain checks for the model and label layout.
