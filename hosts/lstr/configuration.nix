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
      # Run Cohere's transcribe.cpp worker on the GPU; fail loudly instead of falling back to CPU.
      programs.voxtype.settings.cohere.gguf_backend = "vulkan";
      # Filter Vulkan to the discrete GPU rather than the integrated Radeon.
      # VOXTYPE_VULKAN_DEVICE only applies to Whisper; the GGUF worker that runs Cohere
      # inherits the loader filter it would set (VK_LOADER_DRIVERS_SELECT) directly.
      systemd.user.services.voxtype.Service.Environment = [
        "VOXTYPE_VULKAN_DEVICE=nvidia"
        "VK_LOADER_DRIVERS_SELECT=nvidia*"
      ];
    };

    boot.kernelPackages = pkgs.linuxPackages_latest;

    # Stay on the 595 production branch instead of 26.11's `stable` (620.73.04).
    # 620 has open regressions matching this laptop (RTX 50 + PRIME offload, open modules,
    # kernel 7.3, hibernate): GPU stuck suspended after hybrid-sleep or a failed hibernate
    # (https://forums.developer.nvidia.com/t/390264), plus Wayland flip timeouts and
    # DX11 game hangs (https://forums.developer.nvidia.com/t/388030).
    # Revisit once a later 620.x point release settles.
    hardware.nvidia.package = lib.mkForce (config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "595.112.07";
      sha256_64bit = "sha256-Gjjs1Tii2mIypzMBhAY69Z6fyUbJCMylVb0HkJhIufA=";
      sha256_aarch64 = "sha256-7qQuOKX9xS/wpKa+bEOqsS2euJjJu182vl+6UU6bxR0=";
      openSha256 = "sha256-nQnXGCcvo4i7eGaVft3Xc9dRUPPH0v9Zi87cfI4i/Ys=";
      settingsSha256 = "sha256-2bWSou/9J3EojhSRXBol/+yGGu2XZ6EuCptb5qXHM14=";
      persistencedSha256 = "sha256-cGMEUXN7WPu822zZDLTSu6Owj8VXG4PNmhe9oKqMMKI=";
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
