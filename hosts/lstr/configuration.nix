{self, ...}: {
  flake.nixosModules.lstr-configuration = {
    pkgs-unstable,
    hostname,
    username,
    config,
    inputs,
    pkgs,
    lib,
    ...
  }: let
    nonsecrets = lib.importTOML "${inputs.notsecrets}/default.toml";
  in {
    imports = [
      self.nixosModules.homeworld-certificate
      self.nixosModules.firewall-defaults
      self.nixosModules.openssh-defaults
      self.nixosModules.opentabletdriver
      self.nixosModules.binfmt-aarch64
      self.nixosModules.languagetool
      self.nixosModules.development
      self.nixosModules.nix-index
      self.nixosModules.wireshark
      self.nixosModules.desktop
      self.nixosModules.docker
      self.nixosModules.laptop
      self.nixosModules.nvidia
      self.nixosModules.nixvim
      self.nixosModules.tmux
      self.nixosModules.qemu
      self.nixosModules.adb
      self.nixosModules.tor
      self.nixosModules.voxtype
    ];

    programs.voxtype.package = inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system}.vulkan;
    home-manager.users.${username} = {
      programs.voxtype.model.name = "large-v3-turbo";
      # Filter Vulkan to the discrete GPU rather than the integrated Radeon.
      systemd.user.services.voxtype.Service.Environment = [
        "VOXTYPE_VULKAN_DEVICE=nvidia"
      ];
    };

    boot.kernelPackages = pkgs.linuxPackages_latest;

    hardware.nvidia.package = lib.mkForce (config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "595.99.02";
      sha256_64bit = "sha256-6HR3lYv3YwcFSTJL1a1slI66btIQ5EAFs+/4SUD24ew=";
      sha256_aarch64 = "sha256-CCqHZTN2KNOZ4yZp2rDcuRJp9pHfRw47k4m4dWnS/2w=";
      openSha256 = "sha256-T36x/jx8yQ8l3LFp1rZIrTfcSwbGy8YSAvXOUSptpb4=";
      settingsSha256 = "sha256-GYCcnxfKPrTCrsmd25sMyzfC5cqJQJx0c31haooyTYM=";
      persistencedSha256 = "sha256-VyKtF/HdHPQrHHK6opSO69M72LmnGZtauuchj9uuje8=";
    });

    services.flatpak.packages = lib.mkIf config.services.flatpak.enable [
      "app.zen_browser.zen"
      "org.torproject.torbrowser-launcher"
      "io.github.tdesktop_x64.TDesktop"
      "md.obsidian.Obsidian"
      "org.signal.Signal"
      "chat.simplex.simplex"
      "com.obsproject.Studio"
      "app.grayjay.Grayjay"
      "org.onlyoffice.desktopeditors"
      "com.valvesoftware.SteamLink"
      "org.gajim.Gajim"
      "org.kde.krita"
      "at.vintagestory.VintageStory"
      "io.github.maniacx.BudsLink"
      "org.gnome.gitlab.somas.Apostrophe"
      "io.m51.Gelly"
    ];

    # <laptop-hibernation>
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
          if ((action.id == "org.freedesktop.login1.hibernate" ||
               action.id == "org.freedesktop.login1.hibernate-multiple-sessions" ||
               action.id == "org.freedesktop.login1.suspend-then-hibernate") &&
              subject.isInGroup("wheel")) {
              return polkit.Result.YES;
          }
      });
    '';
    # </laptop-hibernation>

    # <sops>
    sops.defaultSopsFormat = "yaml";
    sops.defaultSopsFile = ../../secrets/${hostname}/default.yaml;
    sops.age.sshKeyPaths = [
      "/etc/ssh/ssh_host_ed25519_key"
      "/home/${username}/.ssh/id_ed25519"
    ];
    sops.secrets."user/password/hashed" = {};
    sops.secrets."user/password/hashed".neededForUsers = true;
    # </sops>

    # <docker>
    virtualisation.docker.storageDriver = "btrfs";
    hardware.nvidia-container-toolkit.enable = lib.mkForce true;
    # </docker>

    # <docker>
    nixpkgs.overlays = [
      (self: super: {devenv = pkgs-unstable.devenv;})
    ];
    # <docker>

    nixpkgs.config.allowUnfree = true;

    time.timeZone = "Europe/Lisbon";

    # Users are immutable and managed by NixOS
    users.mutableUsers = false;

    # Define a user account. Don't forget to set a password with ‘passwd’.
    users.users.${username} = {
      useDefaultShell = true;
      hashedPasswordFile = config.sops.secrets."user/password/hashed".path;
      isNormalUser = true;
      description = "Ivan Zatevakhin";
      extraGroups = [
        "wheel"
        "dialout"
      ];

      openssh.authorizedKeys.keys = [
        nonsecrets.authorized_keys.klbr
        nonsecrets.authorized_keys.ntgh
      ];
    };

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It‘s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "24.05"; # Did you read the comment?
  };
}
