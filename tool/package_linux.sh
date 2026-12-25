#!/usr/bin/env bash
set -euo pipefail

# Run in the Ubuntu 22.04 release environment after flutter build linux --release.
project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
bundle_dir=${1:-"$project_dir/build/linux/x64/release/bundle"}
output_file=${2:-"$project_dir/build/dist/anishka-linux-x86_64.AppImage"}
package_dir="$project_dir/build/appimage"
tools_dir="$package_dir/tools"
app_dir="$package_dir/AppDir"
app_id=com.finesoldatik.anishka

for dependency in curl file pkg-config desktop-file-validate; do
  command -v "$dependency" >/dev/null || {
    echo "Missing packaging dependency: $dependency" >&2
    exit 1
  }
done
test -x "$bundle_dir/anishka"
test -f "$bundle_dir/lib/libapp.so"
test -x "$bundle_dir/lib/anishka_source_worker"
test -f "$bundle_dir/lib/libquickjs_c_bridge_plugin.so"
desktop-file-validate "$project_dir/linux/$app_id.desktop"

mkdir -p "$tools_dir" "$(dirname -- "$output_file")"
download_tool() {
  local tool_file=$1 tool_url=$2
  if [[ ! -s "$tools_dir/$tool_file" ]]; then
    curl --fail --location --retry 3 "$tool_url" -o "$tools_dir/$tool_file.download"
    mv "$tools_dir/$tool_file.download" "$tools_dir/$tool_file"
  fi
  chmod +x "$tools_dir/$tool_file"
}
download_tool linuxdeploy-x86_64.AppImage \
  https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
download_tool linuxdeploy-plugin-gtk.sh \
  https://raw.githubusercontent.com/linuxdeploy/linuxdeploy-plugin-gtk/master/linuxdeploy-plugin-gtk.sh

# Keep Flutter's data/ and lib/ paths relative to its executable. linuxdeploy
# supplies system libraries in usr/lib; the symlink also exposes libapp.so at
# the path expected by Flutter's Linux embedder.
rm -rf -- "$app_dir"
install -Dm755 "$bundle_dir/anishka" "$app_dir/usr/bin/anishka"
cp -a "$bundle_dir/data" "$app_dir/usr/bin/data"
cp -a "$bundle_dir/lib" "$app_dir/usr/lib"
ln -s ../lib "$app_dir/usr/bin/lib"
install -Dm644 "$project_dir/linux/$app_id.desktop" \
  "$app_dir/usr/share/applications/$app_id.desktop"
install -Dm644 "$project_dir/linux/runner/resources/app_icon.png" \
  "$app_dir/usr/share/icons/hicolor/256x256/apps/$app_id.png"
install -Dm644 "$project_dir/LICENSE" \
  "$app_dir/usr/share/licenses/anishka/LICENSE"

# The GTK plugin bundles schemas, loaders and input modules; libmpv brings its
# FFmpeg/audio dependencies. Graphics drivers and glibc remain host libraries.
export PATH="$tools_dir:$PATH"
export APPIMAGE_EXTRACT_AND_RUN=1
export ARCH=x86_64
export LDAI_OUTPUT="$output_file"
export DEPLOY_GTK_VERSION=3
"$tools_dir/linuxdeploy-x86_64.AppImage" \
  --appdir "$app_dir" \
  --executable "$app_dir/usr/bin/anishka" \
  --library "$(pkg-config --variable=libdir mpv)/libmpv.so" \
  --desktop-file "$app_dir/usr/share/applications/$app_id.desktop" \
  --icon-file "$app_dir/usr/share/icons/hicolor/256x256/apps/$app_id.png" \
  --plugin gtk \
  --output appimage

test -s "$output_file"
chmod +x "$output_file"
echo "Built $output_file"
