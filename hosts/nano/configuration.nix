{self, ...}: {
  flake.nixosModules.nano-configuration = {
    hostname,
    username,
    config,
    pkgs,
    lib,
    ...
  }: {
    imports = [
      self.nixosModules.mdns-resolved
      self.nixosModules.docker
      self.nixosModules.searxng
      self.nixosModules.nano-swap
    ];

    sops.defaultSopsFormat = "yaml";
    sops.defaultSopsFile = ../../secrets/${hostname}/default.yaml;
    sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    sops.secrets."user/password/hashed".neededForUsers = true;
    sops.secrets."root/password/hashed".neededForUsers = true;

    systemd.tmpfiles.rules = [
      "d /home/${username}/workspace 0700 ${username} users - -"
    ];

    virtualisation.docker.enableOnBoot = true;
    hardware.nvidia-container-toolkit.enable = true;

    nix.gc = {
      dates = lib.mkForce "weekly";
      options = lib.mkForce "--delete-older-than 14d";
    };

    nixpkgs.config = {
      allowUnfree = true;
      cudaSupport = true;
      cudaCapabilities = ["8.7"];
    };

    users.mutableUsers = false;
    users.users.${username} = {
      uid = 1000;
      isNormalUser = true;
      description = "Aya System3";
      hashedPasswordFile = config.sops.secrets."user/password/hashed".path;
      extraGroups = ["wheel" "video" "docker"];
    };
    users.users.root.hashedPasswordFile = config.sops.secrets."root/password/hashed".path;

    # mkHost disables security.sudo. This is the sudo-rs equivalent of nano's NOPASSWD rule.
    security.sudo-rs.extraRules = [
      {
        users = [username];
        commands = [
          {
            command = "ALL";
            options = ["NOPASSWD"];
          }
        ];
      }
    ];

    time.timeZone = "Europe/Lisbon";
    networking.hostName = hostname;
    networking.firewall.enable = lib.mkForce false;

    # Password SSH stays until an authorized key is installed. openssh-defaults would lock this host out.
    services.openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        PermitRootLogin = "yes";
        PasswordAuthentication = true;
        X11Forwarding = true;
      };
    };

    # /nix/store is nobody:nogroup here, so the systemd ssh-proxy include breaks git-over-ssh.
    programs.ssh.systemd-ssh-proxy.enable = false;
    programs.ssh.extraConfig = ''
      Host github.com-japanese
          Hostname github.com
          IdentityFile /home/${username}/.ssh/japanese_deploy_key
          IdentitiesOnly yes
    '';

    environment.systemPackages = [
      pkgs.direnv
      pkgs.ffmpeg
      pkgs.gh
      pkgs.whisper-cpp
    ];

    # Installed as 25.05. Do not bump this on the existing machine.
    system.stateVersion = "25.05";
  };
}
