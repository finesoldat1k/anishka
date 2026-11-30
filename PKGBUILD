# Maintainer: finesoldat1k <https://github.com/finesoldat1k>
pkgname=anishka-git
pkgver=1.0.0.r24.gc8b8cbd
pkgrel=2
pkgdesc='Anime client with multiple streaming sources and a built-in player'
arch=('x86_64')
url='https://github.com/finesoldat1k/anishka'
license=('MIT')
depends=('gcc-libs' 'glibc' 'gtk3' 'libepoxy' 'libglvnd' 'mpv' 'gsettings-desktop-schemas' 'hicolor-icon-theme' 'desktop-file-utils' 'xdg-utils')
makedepends=('clang' 'cmake' 'curl' 'git' 'glib2-devel' 'ninja' 'pkgconf' 'unzip' 'xz')
provides=('anishka')
conflicts=('anishka')
options=('!strip' '!debug')
source=(
  'anishka::git+https://github.com/finesoldat1k/anishka.git#branch=main'
  'flutter-sdk::git+https://github.com/flutter/flutter.git#tag=3.50.1'
)
sha256sums=('SKIP' 'SKIP')

pkgver() {
  cd "$srcdir/anishka"
  local app_version
  app_version=$(sed -n 's/^version: \([^+[:space:]]*\).*$/\1/p' pubspec.yaml)
  printf '%s.r%s.g%s' "$app_version" "$(git rev-list --count HEAD)" "$(git rev-parse --short HEAD)"
}

prepare() {
  # All SDK downloads and pub dependencies stay in the makepkg build directory.
  export PUB_CACHE="$srcdir/pub-cache"
  export FLUTTER_SUPPRESS_ANALYTICS=true
  export DART_SUPPRESS_ANALYTICS=true
  export CI=true
  "$srcdir/flutter-sdk/bin/flutter" precache --linux
  cd "$srcdir/anishka"
  "$srcdir/flutter-sdk/bin/flutter" pub get
}

build() {
  export PUB_CACHE="$srcdir/pub-cache"
  export FLUTTER_SUPPRESS_ANALYTICS=true
  export DART_SUPPRESS_ANALYTICS=true
  export CI=true
  cd "$srcdir/anishka"
  "$srcdir/flutter-sdk/bin/flutter" build linux --release --no-pub
}

package() {
  cd "$srcdir/anishka"
  local bundle=build/linux/x64/release/bundle
  install -dm755 "$pkgdir/usr/lib/anishka" "$pkgdir/usr/bin"
  cp -a "$bundle/anishka" "$bundle/data" "$bundle/lib" "$pkgdir/usr/lib/anishka/"
  ln -s ../lib/anishka/anishka "$pkgdir/usr/bin/anishka"
  install -Dm644 linux/com.finesoldatik.anishka.desktop \
    "$pkgdir/usr/share/applications/com.finesoldatik.anishka.desktop"
  install -Dm644 linux/runner/resources/app_icon.png \
    "$pkgdir/usr/share/icons/hicolor/256x256/apps/com.finesoldatik.anishka.png"
  install -Dm644 LICENSE "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
}
