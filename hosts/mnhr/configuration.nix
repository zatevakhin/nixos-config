{self, ...}: {
  flake.nixosModules.mnhr-configuration = {
    hostname,
    username,
    config,
    pkgs,
    lib,
    ...
  }: {
    imports = [
      self.nixosModules.homeworld-certificate
      self.nixosModules.firewall-defaults
      self.nixosModules.openssh-defaults
      self.nixosModules.mdns-resolved
      self.nixosModules.jellyseerr
      self.nixosModules.docker
      self.nixosModules.tmux
      self.nixosModules.tor
      # High-Availability Services
      self.nixosModules.ha-adguard
      self.nixosModules.ha-glance
      self.nixosModules.ha-step-ca
    ];

    # <kernel>
    boot.kernelPackages = pkgs.linuxPackagesFor (pkgs.linux.override {
      structuredExtraConfig = with pkgs.lib.kernel; {
        NOVA_CORE = pkgs.lib.mkForce unset;
        DRM_NOVA = pkgs.lib.mkForce unset;
      };

      argsOverride = rec {
        src = pkgs.fetchurl {
          url = "mirror://kernel/linux/kernel/v6.x/linux-${version}.tar.xz";
          sha256 = "sha256-XzBPDEU9h6x2Ugc1naT1pzOTnRWV7yWPGAkZT6GNuns=";
        };
        version = "6.16.11";
        modDirVersion = "6.16.11";
      };
    });
    # </kernel>

    # <nix>
    nix.package = lib.mkForce pkgs.nix;
    nix.settings.experimental-features = lib.mkForce ["nix-command" "flakes"];
    # </nix>

    # <sops>
    sops.defaultSopsFormat = "yaml";
    sops.defaultSopsFile = ../../secrets/${hostname}/default.yaml;
    sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    sops.secrets."user/password/hashed" = {};
    sops.secrets."user/password/hashed".neededForUsers = true;
    sops.secrets.ssh-authorized-key-lstr.key = "ssh/authorized/lstr";
    # </sops>

    # <docker>
    virtualisation.docker.storageDriver = lib.mkForce null;
    # </docker>

    # <networking>
    networking.firewall.enable = lib.mkForce false;
    networking.hostName = hostname;
    networking.hostId = "906df12d";
    # </networking>

    nixpkgs.config.allowUnfree = true;

    # Set time zone.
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
      ];
    };

    # <openssh>
    # HACK: What and Why? Because I can't do something like this with sops-nix.
    # ```nix
    # users.users.root.openssh.authorizedKeys.keyFiles = [
    #   sops.secrets.ssh-authorized-key-xxx.path
    # ];
    # ```
    # <hack>
    services.openssh.authorizedKeysInHomedir = lib.mkForce false;

    sops.templates."ssh-authorized-keys-for-${username}" = {
      content = ''
        ${config.sops.placeholder.ssh-authorized-key-lstr}
      '';
      owner = username; # NOTE: or ${username} will not be able to enter trough ssh.
    };

    environment.etc."ssh-authorized-keys-for-${username}" = {
      target = "ssh/authorized_keys.d/${username}";
      source = config.sops.templates."ssh-authorized-keys-for-${username}".path;
    };

    sops.templates."ssh-authorized-keys-for-${config.users.users.root.name}".content = ''
      ${config.sops.placeholder.ssh-authorized-key-lstr}
    '';

    environment.etc."ssh-authorized-keys-for-${config.users.users.root.name}" = {
      target = "ssh/authorized_keys.d/${config.users.users.root.name}";
      source = config.sops.templates."ssh-authorized-keys-for-${config.users.users.root.name}".path;
    };
    # </hack>

    sops.secrets.secret_key = {
      sopsFile = ../../secrets/${hostname}/tor.yaml;
      format = "yaml";
      key = "services/ssh/secret_key";
      owner = config.systemd.services.tor.serviceConfig.User;
    };

    # <ssh-over-tor>
    services.tor.relay.onionServices = {
      ssh = {
        version = 3;
        secretKey = config.sops.secrets.secret_key.path;
        map = [
          {
            port = 22;
            target = {
              addr = "127.0.0.1";
              port = 22;
            };
          }
        ];
      };
    };
    # </ssh-over-tor>
    # </openssh>

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It‘s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "24.11"; # Did you read the comment?
  };
}
