{ lib, fetchurl, appimageTools }:

let
  pname = "anishka";
  version = "1.2.0";
  src = fetchurl {
    url = "https://github.com/finesoldat1k/anishka/releases/download/v${version}/anishka-linux-x86_64.AppImage";
    sha256 = "dbdebb74cc8361fbb15b421bba0c6c6d807cb361b0966e7611e62bc293cecedc";
  };
  appimageContents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    install -Dm644 ${appimageContents}/usr/share/applications/com.finesoldatik.anishka.desktop \
      $out/share/applications/com.finesoldatik.anishka.desktop
    substituteInPlace $out/share/applications/com.finesoldatik.anishka.desktop \
      --replace-fail "Exec=anishka" "Exec=$out/bin/anishka"
    install -Dm644 ${appimageContents}/usr/share/icons/hicolor/256x256/apps/com.finesoldatik.anishka.png \
      $out/share/icons/hicolor/256x256/apps/com.finesoldatik.anishka.png
    install -Dm644 ${appimageContents}/usr/share/licenses/anishka/LICENSE \
      $out/share/licenses/anishka/LICENSE
  '';

  meta = {
    description = "Anime player with multiple sources and local watch progress";
    homepage = "https://github.com/finesoldat1k/anishka";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "anishka";
  };
}
