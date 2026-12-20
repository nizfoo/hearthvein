#!/usr/bin/env bash
# Exports the "Web" preset and commits it to the gh-pages branch, which GitHub Pages serves.
# Run from the repository root in CI, after get_godot.sh and import.sh.
set -euo pipefail
GODOT="${GODOT:-godot}"
VER="${GODOT_VERSION:-4.8-stable}"
TPL_DIR="$HOME/.local/share/godot/export_templates/${VER/-/.}"
if [ ! -f "$TPL_DIR/web_nothreads_release.zip" ]; then
  mkdir -p "$TPL_DIR" "$HOME/tpl"
  curl -fsSL --retry 3 -o "$HOME/tpl/t.tpz" \
    "https://github.com/godotengine/godot/releases/download/${VER}/Godot_v${VER}_export_templates.tpz"
  unzip -q -o "$HOME/tpl/t.tpz" -d "$HOME/tpl"
  mv "$HOME/tpl/templates/"* "$TPL_DIR/"
  rm -rf "$HOME/tpl"
fi
rm -rf build/web && mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html 2>&1 | tee ci-logs/export.log
test -s build/web/index.pck && test -s build/web/index.wasm
subject="$(git log -1 --format=%s)"
sha="$(git rev-parse --short HEAD)"
git fetch --depth=1 origin gh-pages
git worktree add -f ../pages origin/gh-pages
find ../pages -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -r build/web/. ../pages/
touch ../pages/.nojekyll ../pages/.gdignore
cd ../pages
git add -A
if git diff --cached --quiet; then echo "Nothing changed in the build."; exit 0; fi
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
  commit -q -m "Publish: ${subject} (${sha})"
git push origin HEAD:gh-pages
echo "Published ${sha} to gh-pages."
