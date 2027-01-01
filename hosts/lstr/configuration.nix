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

    programs.voxtype.package = let
      vt = inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system};
      # Link system SQLite in the Vulkan binaries, not the outer PATH wrapper.
      unwrapped = vt.voxtype-vulkan-unwrapped.overrideAttrs (old: {
        buildInputs = old.buildInputs ++ [pkgs-unstable.sqlite];
        # history.retain_audio, and `history pause` with a config in the Nix store.
        patches = (old.patches or []) ++ [./voxtype-history-audio.patch];
        nativeCheckInputs = old.nativeCheckInputs ++ [pkgs-unstable.ffmpeg-headless];
      });
    in
      vt.vulkan.overrideAttrs {paths = [unwrapped];};
    home-manager.users.${username} = {
      # Run Cohere's transcribe.cpp worker on the GPU; fail loudly instead of falling back to CPU.
      programs.voxtype.settings.cohere.gguf_backend = "vulkan";
      # Keep the sound of each dictation as long as its text; needs the patch above.
      programs.voxtype.settings.history.retain_audio = true;
      # Filter Vulkan to the discrete GPU rather than the integrated Radeon.
      # VOXTYPE_VULKAN_DEVICE only applies to Whisper; the GGUF worker that runs Cohere
      # inherits the loader filter it would set (VK_LOADER_DRIVERS_SELECT) directly.
      systemd.user.services.voxtype.Service.Environment = [
        "VOXTYPE_VULKAN_DEVICE=nvidia"
        "VK_LOADER_DRIVERS_SELECT=nvidia*"
      ];
    };

    boot.kernelPackages = pkgs.linuxPackages_latest;

    # Chose 620.85.02 on 2026-12-28: 595 fails to compile against Linux 7.4.
    # Hibernation is untested on lstr; the upstream GPU suspend bug remains open:
    # https://forums.developer.nvidia.com/t/390264
    hardware.nvidia.package = lib.mkForce (config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "620.85.02";
      sha256_64bit = "sha256-fk2KHmkMo9S5vVZQ0ZRQuGTvlw600Kizp038uEOV5TQ=";
      sha256_aarch64 = "sha256-h30YwEDEoCJG7wpY3zQ9xgajWTrbn8NCvEnm/Tb4vfI=";
      openSha256 = "sha256-pMAfJikevW482raBJdRBfqMwP9tJemA2znTVJRumPCo=";
      settingsSha256 = "sha256-FNI2CPrH4Bwde4lHH4jiR8veuZLkz9mzJqnYfRRkMws=";
      persistencedSha256 = "sha256-VpnStvOPKS7teaUY3enObBuDSaS4F1p71ZyXBV8T8as=";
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

    # Repeated oneshot starts hit start-limit-hit even after all wrappers are in place.
    systemd.services.suid-sgid-wrappers.serviceConfig.RemainAfterExit = true;

    # SearXNG can time out before DNS is ready at boot; keep retrying until it starts.
    systemd.services.searx = {
      unitConfig.StartLimitIntervalSec = 0;
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };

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
      (_: _: {
        # devenv's Nix 2.35 fork needs the 2.35 component set (nixpkgs 8ce2e1233).
        devenv = pkgs-unstable.devenv.override {
          nixVersions.nixComponents_git = pkgs-unstable.nixVersions.nixComponents_2_35;
        };
      })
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
