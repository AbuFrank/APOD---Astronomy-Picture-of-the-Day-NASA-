#!/usr/bin/env bash
set -euo pipefail

# Config
API_KEY="${APOD_API_KEY:-DEMO_KEY}"
COUNT=10 # fallback batch size and save count
IMG_DIR="${HOME}/Pictures/APOD"
# Use xdg-user-dir if available to find Desktop, else default to ~/Desktop
TXT_DIR="$(command -v xdg-user-dir >/dev/null 2>&1 && xdg-user-dir DESKTOP || echo "${HOME}/Desktop")"
WALL_CMD="${APOD_WALL_CMD:-}"

mkdir -p "${IMG_DIR}" "${TXT_DIR}"

# --- helpers ---
pick_first_jpg_png_obj() {
  # reads JSON array from stdin; returns the first *object* whose hdurl/url ends in .jpg/.jpeg/.png
  jq -c '
    map(
      select(.media_type=="image" and ((.hdurl // .url) != null))
    )
    | map(select((.hdurl // .url) | test("\\.(jpg|jpeg|png)$"; "i")))
    | .[0] // empty
  '
}

write_meta_txt() {
  # $1 = JSON file (object) to read fields from
  # $2 = path to .txt to write
  local json="$1" txt="$2"
  local title date explanation copyright url
  title="$(jq -r '.title // ""' "$json")"
  date="$(jq -r '.date // ""' "$json")"
  explanation="$(jq -r '.explanation // ""' "$json")"
  copyright="$(jq -r '.copyright // ""' "$json")"
  url="$(jq -r '.hdurl // .url // ""' "$json")"

  {
    printf 'Title: %s\n' "$title"
    printf 'Date: %s\n' "$date"
    printf 'URL: %s\n' "$url"
    if [[ -n "$copyright" && "$copyright" != "null" ]]; then
      printf 'Copyright: %s\n' "$copyright"
    fi
    printf '\nExplanation:\n%s\n' "$explanation"
  } > "$txt"
}

apply_wallpaper() {
  # $1 = URL (must be jpg/png), $2 = output image path
  local url="$1" out="$2"
  curl -fsSL -o "${out}" "${url}"

  # sanity check: make sure it's actually an image file if `file` exists
  if command -v file >/dev/null 2>&1; then
    [[ "$(file --mime-type -b "${out}")" == image/* ]] || { rm -f "${out}"; return 1; }
  fi

  if [[ -n "$WALL_CMD" ]]; then
    # If WALL_CMD includes arguments (like gsettings), handle both cases
    eval "$WALL_CMD \"$out\""
    echo "APOD wallpaper set via $WALL_CMD: $out"
    return 0
  else
    echo "No APOD_WALL_CMD defined. Skipping wallpaper apply."
    return 1
  fi
}

prune_latest() {
  local dir="$1"
  # Sort newest first, keep the first $COUNT, delete the rest.
  mapfile -t TO_DELETE_IMG < <(
    ls -1t -- "$dir"/apod-* 2>/dev/null | sed -n "$((COUNT+1)),\$p"
  )
  if (( ${#TO_DELETE_IMG[@]} > 0 )); then
    printf '%s\0' "${TO_DELETE_IMG[@]}" | xargs -0 -r rm --
  fi

  # desktop notes
  mapfile -t TO_DELETE_TXT < <(
    ls -1t -- "$TXT_DIR"/apod-* 2>/dev/null | sed -n "$((COUNT+1)),\$p"
  )
  if (( ${#TO_DELETE_TXT[@]} > 0 )); then
    printf '%s\0' "${TO_DELETE_TXT[@]}" | xargs -0 -r rm --
  fi
}

# --- Step 1: try today's APOD ---
TODAY_JSON="$(mktemp)"
curl -fsSL "https://api.nasa.gov/planetary/apod?api_key=${API_KEY}&thumbs=true" > "${TODAY_JSON}"

USE_TODAY=false
CANDIDATE_URL=""
if [[ "$(jq -r '.media_type' "${TODAY_JSON}")" == "image" ]]; then
  CANDIDATE_URL="$(jq -r '.hdurl // .url // empty' "${TODAY_JSON}")"
  if [[ -n "${CANDIDATE_URL}" && "${CANDIDATE_URL}" =~ \.(jpg|jpeg|png)(\?|$) ]]; then
    USE_TODAY=true
  fi
fi

if $USE_TODAY; then
  apod_date="$(jq -r '.date' "${TODAY_JSON}")"
  ext="${CANDIDATE_URL##*.}"; ext="${ext%%\?*}"; ext="${ext,,}"
  img_path="${IMG_DIR}/apod-${apod_date}.${ext}"
  txt_path="${TXT_DIR}/apod-${apod_date}.txt"

  if apply_wallpaper "${CANDIDATE_URL}" "${img_path}"; then
    write_meta_txt "${TODAY_JSON}" "${txt_path}"
    rm -f "${TODAY_JSON}"
    prune_latest "${IMG_DIR}"
    exit 0
  fi
fi
rm -f "${TODAY_JSON}"

# --- Step 2: fallback to 10 random APODs ---
RAND_JSON="$(mktemp)"
curl -fsSL "https://api.nasa.gov/planetary/apod?api_key=${API_KEY}&count=${COUNT}&thumbs=true" > "${RAND_JSON}"

# pick a single object that matches
PICK_JSON="$(mktemp)"
pick_first_jpg_png_obj < "${RAND_JSON}" > "${PICK_JSON}"

if [[ -s "${PICK_JSON}" ]]; then
  RAND_URL="$(jq -r '.hdurl // .url' "${PICK_JSON}")"
  apod_date="$(jq -r '.date' "${PICK_JSON}")"
  ext="${RAND_URL##*.}"; ext="${ext%%\?*}"; ext="${ext,,}"
  img_path="${IMG_DIR}/apod-${apod_date}.${ext}"
  txt_path="${TXT_DIR}/apod-${apod_date}.txt"

  if apply_wallpaper "${RAND_URL}" "${img_path}"; then
    write_meta_txt "${PICK_JSON}" "${txt_path}"
    rm -f "${RAND_JSON}" "${PICK_JSON}"
    prune_latest "${IMG_DIR}"
    exit 0
  fi
fi

rm -f "${RAND_JSON}" "${PICK_JSON}"

# If no valid image found or apply failed, do nothing (keep current wallpaper)
echo "APOD: no JPG/PNG usable today or in fallback (count=${COUNT}). Leaving current wallpaper unchanged."
exit 0
