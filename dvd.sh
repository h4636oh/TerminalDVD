#!/usr/bin/env bash
# Terminal DVD screensaver — bounce ASCII art off the edges.
set -euo pipefail

# Force unbuffered stdout so frames appear immediately (line-buffering
# hides all output because we never print newlines).
if [[ -z "${DVD_UNBUFFERED:-}" ]] && command -v stdbuf >/dev/null 2>&1; then
  export DVD_UNBUFFERED=1
  exec stdbuf -o0 -e0 "$0" "$@"
fi

COLOR_IDX=0
MONO=0
SPEED_MS=50
ART_FILE=""

usage() {
  cat <<'EOF'
Usage: dvd.sh [options]

  -f, --file PATH   Load custom art from a text file (UTF-8)
  -c, --color N     Color index (0–7); start color when cycling, fixed with --mono
  -m, --mono        Single color — do not change color on bounce
  -s, --speed MS    Frame delay in ms, default 50
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--file)
      [[ $# -ge 2 ]] || { echo "error: $1 requires a path" >&2; exit 1; }
      ART_FILE="$2"
      shift 2
      ;;
    -c|--color)
      [[ $# -ge 2 ]] || { echo "error: $1 requires a number" >&2; exit 1; }
      COLOR_IDX="$2"
      shift 2
      ;;
    -m|--mono)
      MONO=1
      shift
      ;;
    -s|--speed)
      [[ $# -ge 2 ]] || { echo "error: $1 requires milliseconds" >&2; exit 1; }
      SPEED_MS="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if ! [[ "$COLOR_IDX" =~ ^[0-7]$ ]]; then
  echo "error: color must be an integer 0–7" >&2
  exit 1
fi
if ! [[ "$SPEED_MS" =~ ^[0-9]+$ ]] || [[ "$SPEED_MS" -lt 1 ]]; then
  echo "error: speed must be a positive integer (ms)" >&2
  exit 1
fi

# Bold + basic colors (widely supported). Index 0–7.
COLORS=(31 32 33 34 35 36 37 32)
CORNER_COLOR=37

# Plain ASCII so ambiguous-width Unicode glyphs can't vanish in Konsole.
DEFAULT_ART=$' ____  _   _ ____  \n|  _ \\| | | |  _ \\ \n| | | | | | | | | |\n| |_| | |_| | |_| |\n|____/ \\___/|____/ '

load_art() {
  local raw
  if [[ -n "$ART_FILE" ]]; then
    [[ -f "$ART_FILE" ]] || { echo "error: art file not found: $ART_FILE" >&2; exit 1; }
    raw=$(<"$ART_FILE")
  else
    raw="$DEFAULT_ART"
  fi

  ART_LINES=()
  ART_W=0
  local line stripped len
  while IFS= read -r line || [[ -n "$line" ]]; do
    stripped="${line%"${line##*[![:space:]]}"}"
    if [[ -z "${line//[[:space:]]/}" ]]; then
      stripped=""
    fi
    ART_LINES+=("$stripped")
    # Column width: ${#} is byte length in C locale / char length in UTF-8 bash.
    # Prefer python for East-Asian width when available.
    if command -v python3 >/dev/null 2>&1; then
      len=$(WIDTH_STR="$stripped" python3 -c '
import os, unicodedata
s = os.environ.get("WIDTH_STR", "")
w = 0
for ch in s:
    e = unicodedata.east_asian_width(ch)
    w += 2 if e in ("W", "F") else 1
print(w)
')
    else
      len=${#stripped}
    fi
    (( len > ART_W )) && ART_W=$len
  done <<<"$raw"

  ART_H=${#ART_LINES[@]}
  if (( ART_H < 1 || ART_W < 1 )); then
    echo "error: art is empty" >&2
    exit 1
  fi
}

term_size() {
  if COLS=$(tput cols 2>/dev/null) && ROWS=$(tput lines 2>/dev/null); then
    :
  else
    COLS=${COLUMNS:-80}
    ROWS=${LINES:-24}
  fi
  (( ROWS > 1 )) && (( ROWS-- )) || true
}

cleanup() {
  printf '\e[0m\e[?25h\e[2J\e[H' 2>/dev/null || true
  if [[ -n "${STTY_SAVE:-}" ]]; then
    stty "$STTY_SAVE" 2>/dev/null || stty sane 2>/dev/null || true
  else
    stty sane 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

draw_art() {
  local x=$1 y=$2 code=$3
  local i r
  for (( i = 0; i < ART_H; i++ )); do
    r=$((y + i + 1))
    # Use %s for art so backslashes in custom art are not interpreted
    printf '\e[%d;%dH\e[1;%dm%s\e[0m' "$r" "$((x + 1))" "$code" "${ART_LINES[$i]}"
  done
}

erase_art() {
  local x=$1 y=$2
  local i r blanks
  blanks=$(printf '%*s' "$ART_W" '')
  for (( i = 0; i < ART_H; i++ )); do
    r=$((y + i + 1))
    printf '\e[%d;%dH%s' "$r" "$((x + 1))" "$blanks"
  done
}

load_art
term_size

if (( ART_W > COLS || ART_H > ROWS )); then
  echo "error: art (${ART_W}x${ART_H}) does not fit terminal (${COLS}x${ROWS})" >&2
  exit 1
fi

printf '\e[?25l\e[2J\e[H'

# cbreak mode; frame timing uses read -t (do not use min 0 — that made
# animation depend on keypresses when non-blocking read misbehaved).
STTY_SAVE=$(stty -g 2>/dev/null || true)
stty -echo -icanon 2>/dev/null || true

max_x=$((COLS - ART_W))
max_y=$((ROWS - ART_H))
(( max_x < 0 )) && max_x=0
(( max_y < 0 )) && max_y=0

x=$((RANDOM % (max_x + 1)))
y=$((RANDOM % (max_y + 1)))
dx=1
dy=1
(( RANDOM % 2 )) && dx=-1
(( RANDOM % 2 )) && dy=-1

prev_x=$x
prev_y=$y
color_code=${COLORS[$COLOR_IDX]}
first=1

sleep_secs=$(awk -v ms="$SPEED_MS" 'BEGIN { printf "%.3f", ms / 1000 }')

while true; do
  term_size
  max_x=$((COLS - ART_W))
  max_y=$((ROWS - ART_H))
  (( max_x < 0 )) && max_x=0
  (( max_y < 0 )) && max_y=0
  (( x > max_x )) && x=$max_x
  (( y > max_y )) && y=$max_y

  if (( ! first )); then
    erase_art "$prev_x" "$prev_y"
  fi
  first=0

  next_x=$((x + dx))
  next_y=$((y + dy))
  bounced=0
  hit_x=0
  hit_y=0

  if (( next_x < 0 || next_x > max_x )); then
    dx=$((-dx))
    hit_x=1
    bounced=1
  fi
  if (( next_y < 0 || next_y > max_y )); then
    dy=$((-dy))
    hit_y=1
    bounced=1
  fi

  x=$((x + dx))
  y=$((y + dy))
  (( x < 0 )) && x=0
  (( y < 0 )) && y=0
  (( x > max_x )) && x=$max_x
  (( y > max_y )) && y=$max_y

  if (( bounced && ! MONO )); then
    if (( hit_x && hit_y )); then
      color_code=$CORNER_COLOR
      COLOR_IDX=$(( (COLOR_IDX + 1) % 8 ))
    else
      COLOR_IDX=$(( (COLOR_IDX + 1) % 8 ))
      color_code=${COLORS[$COLOR_IDX]}
    fi
  else
    color_code=${COLORS[$COLOR_IDX]}
  fi

  draw_art "$x" "$y" "$color_code"
  prev_x=$x
  prev_y=$y

  # Wait for frame delay; any key (including space/enter) quits.
  # IFS= so space is not stripped to empty by read.
  key=""
  if IFS= read -r -n 1 -t "$sleep_secs" key 2>/dev/null; then
    break
  fi
  # Closed stdin returns immediately from read -t; keep frame pacing.
  if [[ ! -t 0 ]]; then
    sleep "$sleep_secs"
  fi
done
