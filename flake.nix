{
  description = "Stable Anishka release for Linux";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      anishka = pkgs.callPackage ./nix/package.nix { };
    in
    {
      packages.${system} = {
        inherit anishka;
        default = anishka;
      };

      apps.${system} = {
        default = self.apps.${system}.anishka;
        anishka = {
          type = "app";
          program = "${anishka}/bin/anishka";
          meta.description = "Anishka anime player";
        };
      };

      checks.${system}.desktop = pkgs.runCommand "anishka-desktop-check" {
        nativeBuildInputs = [ pkgs.desktop-file-utils ];
      } ''
        test -x ${anishka}/bin/anishka
        desktop-file-validate ${anishka}/share/applications/com.finesoldatik.anishka.desktop
        grep -Fx "Exec=${anishka}/bin/anishka" ${anishka}/share/applications/com.finesoldatik.anishka.desktop
        grep -Fx "Icon=com.finesoldatik.anishka" ${anishka}/share/applications/com.finesoldatik.anishka.desktop
        test -s ${anishka}/share/icons/hicolor/256x256/apps/com.finesoldatik.anishka.png
        test -s ${anishka}/share/licenses/anishka/LICENSE
        touch $out
      '';
    };
}
