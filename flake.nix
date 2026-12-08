{
  description = "Prizrak-Box — a Mihomo (Clash.Meta) proxy client, packaged for Nix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      # The release ships Linux builds only; everything else installs the
      # upstream .dmg/.exe/.apk from the releases page.
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: rec {
        prizrak-box = pkgs.callPackage ./nix/package.nix { };
        default = prizrak-box;
      });

      overlays.default = final: _prev: {
        prizrak-box = final.callPackage ./nix/package.nix { };
      };

      nixosModules.default =
        { ... }:
        {
          imports = [ ./nix/module.nix ];
          # The module defaults to pkgs.prizrak-box, which only exists once the
          # overlay is applied; importing the module therefore brings it along
          # (the usual flake-module pattern). Users who prefer their own
          # package set can set programs.prizrak-box.package themselves.
          nixpkgs.overlays = [ self.overlays.default ];
        };
      nixosModules.prizrak-box = self.nixosModules.default;

      checks = forAllSystems (pkgs: {
        prizrak-box = self.packages.${pkgs.stdenv.hostPlatform.system}.prizrak-box;

        # Evaluating the module in a throwaway system catches option typos and
        # broken references without needing a full NixOS build. The checked
        # value is the unit plus the profile, not the whole toplevel: a
        # toplevel needs a filesystem and a bootloader, which this test system
        # deliberately does not have.
        module-eval =
          let
            evaluated = nixpkgs.lib.nixosSystem {
              system = pkgs.stdenv.hostPlatform.system;
              modules = [
                self.nixosModules.default
                {
                  programs.prizrak-box.enable = true;
                  nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
                  system.stateVersion = "26.05";
                  security.polkit.enable = true;
                }
              ];
            };
          in
          pkgs.writeText "prizrak-box-module-eval" (
            builtins.toJSON {
              unit = evaluated.config.systemd.services.PrizrakBoxService.serviceConfig;
              enable = evaluated.config.programs.prizrak-box.enable;
              mime = evaluated.config.xdg.mime.defaultApplications;
            }
          );
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
