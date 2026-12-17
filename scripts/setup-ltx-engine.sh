#!/bin/bash
# Prepare the pinned local runtime. Weight downloads separately require the model owner's consent.
set -euo pipefail
root="${STUD0GEN_LTX_ROOT:-$HOME/.local/share/stud0gen/engines/ltx}"
revision=2ab055b98f7590581c56f9e0b2ff55ac56d459b7
if [[ $# != 1 || "$1" != /* || ! -d "$1" ]]; then
  echo 'Usage: setup-ltx-engine.sh /absolute/path/to/existing/models-folder' >&2
  exit 2
fi
models="$(cd "$1" && pwd -P)"
# PyTorch's pinned Ninja build interpolates its library path without quoting.
if [[ "$root" =~ [[:space:]] ]]; then
  echo 'The LTX runtime folder must not contain spaces. Model folders may contain spaces.' >&2
  exit 2
fi
command -v uv >/dev/null || { echo 'Install uv first.' >&2; exit 2; }
mkdir -p "$root"
if [[ ! -d "$root/source/.git" ]]; then
  git clone --filter=blob:none --no-checkout https://github.com/Lightricks/LTX-Desktop.git "$root/source"
fi
if [[ "$(git -C "$root/source" rev-parse HEAD)" != "$revision" || ! -f "$root/source/backend/ltx2_server.py" ]]; then
  git -C "$root/source" fetch --depth 1 origin "$revision"
  git -C "$root/source" checkout --detach "$revision"
fi
[[ -z "$(git -C "$root/source" status --porcelain --untracked-files=no)" ]] || { echo 'The pinned engine source has local changes.' >&2; exit 2; }
uv sync --project "$root/source/backend" --frozen --extra desktop --python 3.13
if [[ -e "$root/models" || -L "$root/models" ]]; then
  [[ "$(cd "$root/models" && pwd -P)" == "$models" ]] || { echo 'The runtime already points to another models folder.' >&2; exit 2; }
else
  ln -s "$models" "$root/models"
fi
printf '%s\n' "$revision" > "$root/engine-revision.txt"
echo "Local runtime prepared. Place the approved LTX 2.5 weights in $models/ltx-2.5."
