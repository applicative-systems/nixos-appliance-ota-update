{
  config,
  pkgs,
  lib,
  modulesPath,
  ...
}:

{
  imports = [
    ./image.nix
    ./update.nix
    ./update-package.nix
    (modulesPath + "/profiles/minimal.nix")
  ];

  system.stateVersion = config.system.nixos.release;
  system.image.id = "bespokeos-minimal";
  system.image.version = lib.mkDefault "1";
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  networking.hostName = "bespokeos-minimal";
  system.disableInstallerTools = true;
  security.sudo.enable = false;

  services.getty.helpLine = ''
    ██████╗ ███████╗███████╗██████╗  ██████╗ ██╗  ██╗███████╗ ██████╗ ███████╗
    ██╔══██╗██╔════╝██╔════╝██╔══██╗██╔═══██╗██║ ██╔╝██╔════╝██╔═══██╗██╔════╝
    ██████╔╝█████╗  ███████╗██████╔╝██║   ██║█████╔╝ █████╗  ██║   ██║███████╗
    ██╔══██╗██╔══╝  ╚════██║██╔═══╝ ██║   ██║██╔═██╗ ██╔══╝  ██║   ██║╚════██║
    ██████╔╝███████╗███████║██║     ╚██████╔╝██║  ██╗███████╗╚██████╔╝███████║
    ╚═════╝ ╚══════╝╚══════╝╚═╝      ╚═════╝ ╚═╝  ╚═╝╚══════╝ ╚═════╝ ╚══════╝

               -={ BespokeOS Minimal version ${config.system.image.version} }=-
  '';
  services.getty.autologinUser = "root";
  users.users.root.initialPassword = "";

  # Systemd & networking
  networking.useNetworkd = true;
  networking.useDHCP = false;
  systemd.network.enable = true;
  systemd.network.networks."10-default" = {
    matchConfig.Name = "en* eth*";
    networkConfig.DHCP = "yes";
  };
  services.resolved.enable = true;
  services.dbus.implementation = "broker";

  # Security, AppArmor & firewall
  security.apparmor.enable = true;
  security.auditd.enable = true;
  security.audit.enable = true;
  networking.nftables.enable = true;
  networking.firewall.enable = true;
  networking.firewall.backend = "firewalld";
  services.firewalld.enable = true;

  # Remote access & containers
  services.openssh.enable = true;
  virtualisation.podman.enable = true;

  # Shells & editors
  programs.fish.enable = true;
  programs.nano.enable = true;

  environment.systemPackages = with pkgs; [
    # Core & disk utilities
    parted
    e2fsprogs
    xfsprogs
    procps
    dosfstools
    efibootmgr
    audit

    # Systemd UKI tooling
    systemdUkify

    # Crypto & dm-verity (cryptsetup provides veritysetup)
    cryptsetup

    # Networking
    iproute2
    iputils
    wireguard-tools
    curl

    # Shell, editors & admin utilities
    bat
    jq
    less
    gnutar
    unzip
    vim
    zip
    zstd
  ];
}
