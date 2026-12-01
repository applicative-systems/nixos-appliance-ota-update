# most of the complexity in this file is only to support cross compilation,
# running the demo on macOS, etc.
# To learn how to build appliance images and use systemd-repart and
# systemd-sysupdate on them, look into ./system-configuration/
{
  description = "Bespoke OS image";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs) lib;

      systems = [
        "x86_64-linux"
        # will work on all these systems but we don't have CI for those
        # now.
        #"aarch64-linux"
        #"aarch64-darwin"
      ];
      forEachSystem =
        f:
        builtins.mapAttrs (system: g: g inputs.nixpkgs.legacyPackages.${system}) (lib.genAttrs systems f);

      toLinux = builtins.replaceStrings [ "darwin" ] [ "linux" ];
      extendConfiguration = c: module: c.extendModules { modules = [ module ]; };

      image = p: p.config.system.build.image;
      sysupdate-package = p: p.config.system.build.sysupdate-package;
    in
    {
      packages = forEachSystem (
        system: pkgs:
        let
          # all these images build on macOS, too.
          # macOS however needs linux-builder setup:
          # https://nixcademy.com/posts/macos-linux-builder/
          linuxSystem = toLinux system;
          mkBaseImage =
            baseConfig:
            extendConfiguration baseConfig (
              { lib, ... }:
              {
                nixpkgs = {
                  buildPlatform = lib.mkDefault linuxSystem;
                  hostPlatform = lib.mkDefault linuxSystem;
                };
                system.image.version = lib.mkDefault "1";
              }
            );
          mkVariantPackages =
            prefix: updatePrefix: baseConfig:
            let
              imgV1 = mkBaseImage baseConfig;
              imgV2 = extendConfiguration imgV1 {
                system.image.version = "2";
              };
            in
            {
              "${prefix}-v1" = image imgV1;
              "${prefix}-v1-x86_64" = image (
                extendConfiguration imgV1 {
                  nixpkgs.hostPlatform = "x86_64-linux";
                }
              );
              "${prefix}-v1-aarch64" = image (
                extendConfiguration imgV1 {
                  nixpkgs.hostPlatform = "aarch64-linux";
                }
              );

              "${updatePrefix}-v2" = sysupdate-package imgV2;
              "${updatePrefix}-v2-x86_64" = sysupdate-package (
                extendConfiguration imgV2 {
                  nixpkgs.hostPlatform = "x86_64-linux";
                }
              );
              "${updatePrefix}-v2-aarch64" = sysupdate-package (
                extendConfiguration imgV2 {
                  nixpkgs.hostPlatform = "aarch64-linux";
                }
              );
            };
        in
        {
          run-image = pkgs.callPackage ./run-image.nix {
            # macOS: Use linux-builder to build OVMF
            OVMF =
              if pkgs.stdenv.hostPlatform.isLinux then
                pkgs.OVMF
              else
                (import inputs.nixpkgs { system = toLinux system; }).OVMF;
          };
        }
        // mkVariantPackages "image" "update" inputs.self.nixosConfigurations.appliance
        // mkVariantPackages "minimal" "minimal-update" inputs.self.nixosConfigurations.minimal
      );

      checks = inputs.self.packages;

      apps = forEachSystem (
        system: pkgs:
        let
          inherit (inputs.self.packages.${system}) run-image;

          vm-demo =
            baseConfig: updatePkg: arch:
            let
              demoSystem = "${arch}-linux";
              inherit (inputs.nixpkgs.legacyPackages.${demoSystem}) OVMF;
            in
            {
              type = "app";
              program =
                let
                  appl = extendConfiguration baseConfig {
                    nixpkgs = {
                      buildPlatform = toLinux system;
                      hostPlatform = demoSystem;
                    };
                    system.image.version = "1";
                    systemd.sysupdate.transfers."10-nix-store".Source.Path = "http://localhost/";
                    systemd.sysupdate.transfers."20-boot-image".Source.Path = "http://localhost/";
                    services.lighttpd = {
                      enable = true;
                      document-root = updatePkg;
                    };
                  };
                  rawImageName = "${appl.config.system.image.id}_1.raw";

                in
                builtins.toString (
                  pkgs.writeShellScript "vm-demo" ''
                    set -euo pipefail
                    workdir=$(mktemp -d)
                    trap 'rm -rf -- "$workdir"' EXIT
                    ${pkgs.zstd}/bin/zstd -d ${image appl}/${rawImageName}.zst -o "$workdir/${rawImageName}"
                    ${pkgs.qemu}/bin/qemu-img resize -f raw "$workdir/${rawImageName}" +6G
                    ${
                      run-image.override {
                        targetArch = arch;
                        inherit OVMF;
                      }
                    }/bin/run-image "$workdir/${rawImageName}"
                  ''
                );
            };
        in
        {
          default = inputs.self.apps.${system}."vm-demo-${pkgs.stdenv.hostPlatform.qemuArch}";
          vm-demo-x86_64 =
            vm-demo inputs.self.nixosConfigurations.appliance inputs.self.packages.${system}.update-v2
              "x86_64";
          vm-demo-aarch64 =
            vm-demo inputs.self.nixosConfigurations.appliance inputs.self.packages.${system}.update-v2
              "aarch64";
          vm-demo-minimal-x86_64 =
            vm-demo inputs.self.nixosConfigurations.minimal inputs.self.packages.${system}.minimal-update-v2
              "x86_64";
          vm-demo-minimal-aarch64 =
            vm-demo inputs.self.nixosConfigurations.minimal inputs.self.packages.${system}.minimal-update-v2
              "aarch64";
        }
      );

      # debug image size on this as shown in:
      # https://nixcademy.com/posts/minimizing-nixos-images/
      nixosConfigurations = {
        appliance = inputs.nixpkgs.lib.nixosSystem {
          modules = [ ./system-configuration/configuration.nix ];
        };
        minimal = inputs.nixpkgs.lib.nixosSystem {
          modules = [ ./system-configuration/minimal.nix ];
        };
      };
    };
}
