# TerminalDVD

A terminal recreation of the classic DVD-player screensaver: ASCII art bounces around your terminal and changes color every time it hits an edge. Corner hits get a little extra flash (unless you’re in mono mode).

Works on **Linux/macOS (bash)** and **Windows (PowerShell)**.

## Quick start

### Bash / Linux / macOS

```bash
chmod +x dvd.sh   # once
./dvd.sh
```

### PowerShell / Windows

```powershell
.\dvd.ps1
```

Press **any key** (or Ctrl+C) to quit. The terminal is restored on exit.

## Options

Both scripts share the same idea:

| Flag (bash) | Flag (PowerShell) | Description |
|-------------|-------------------|-------------|
| `-f`, `--file PATH` | `-f`, `-File PATH` | Load custom art from a UTF-8 text file |
| `-c`, `--color N` | `-c`, `-Color N` | Color index `0`–`7` (start color, or fixed color with mono) |
| `-m`, `--mono` | `-m`, `-Mono` | Keep one color; don’t cycle on bounce |
| `-s`, `--speed MS` | `-s`, `-Speed MS` | Frame delay in milliseconds (default `50`) |
| `-h`, `--help` | `-h`, `-Help` | Show usage |

### Examples

```bash
./dvd.sh
./dvd.sh -f arts/dvd.txt
./dvd.sh --mono -c 2
./dvd.sh -s 30
```

```powershell
.\dvd.ps1
.\dvd.ps1 -File arts/dvd.txt
.\dvd.ps1 -Mono -Color 2
.\dvd.ps1 -Speed 30
```

## Custom art

Drop a plain text file in and point `-f` / `-File` at it:

- One “sprite” made of lines of text (ASCII or UTF-8)
- Trailing spaces on each line are ignored
- Blank lines are kept for spacing
- Width is the longest line; height is the number of lines
- Art must fit inside the terminal, or the script exits with an error

A sample logo lives in [`arts/dvd.txt`](arts/dvd.txt). The same design is embedded as the default when you don’t pass a file.

Example:

```text
 /\
/~~\
DVD
```

```bash
./dvd.sh -f my-logo.txt --mono -c 5
```

## Behavior

- Starts at a random position with diagonal velocity
- Reverses on left/right or top/bottom edges
- Cycles through 8 colors on each bounce (unless `--mono` / `-Mono`)
- On a true corner hit, uses a highlight color before continuing the cycle
- Reacts to terminal resize by re-reading size and clamping position

## Requirements

- **Bash:** a normal terminal emulator (`stdbuf` is used when available for smooth drawing)
- **PowerShell:** Windows PowerShell 5.1 or PowerShell 7+

That’s it — no dependencies beyond the shell.
