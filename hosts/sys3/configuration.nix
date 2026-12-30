{self, ...}: {
  flake.nixosModules.sys3-configuration = {
    hostname,
    username,
    config,
    pkgs,
    pkgs-unstable,
    lib,
    ...
  }: {
    imports = [
      self.nixosModules.homeworld-certificate
      self.nixosModules.firewall-defaults
      self.nixosModules.openssh-defaults
      self.nixosModules.mdns-resolved
      self.nixosModules.docker
      self.nixosModules.wireshark
      self.nixosModules.tmux
      self.nixosModules.searxng
      self.nixosModules.llama-cpp
    ];

    environment.systemPackages = with pkgs; [
      whisper-cpp
      fastfetch
      direnv
      ffmpeg
      gh
    ];

    # <sops>
    sops.defaultSopsFormat = "yaml";
    sops.defaultSopsFile = ../../secrets/${hostname}/default.yaml;
    sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    sops.secrets."user/password/hashed" = {};
    sops.secrets."user/password/hashed".neededForUsers = true;
    sops.secrets.ssh-authorized-key-lstr.key = "ssh/authorized/lstr";
    # </sops>

    # <docker>
    virtualisation.docker = {
      enable = true;
      enableOnBoot = true;
    };
    hardware.nvidia-container-toolkit.enable = true;
    # </docker>

    # <llama.cpp>
    # Same router setup as lstr's embedder (hosts/lstr/modules/llama-cpp.nix), served on the LAN.
    # OpenAI-compatible: POST http://sys3:3333/v1/embeddings, model = "ggml-org/embeddinggemma-2-bf16"
    #   text:  {"input": "task: search result | query: ..."}
    #   media: {"input": [{"content": [{"type": "image_url", "image_url": {"url": "data:image/png;base64,..."}}]}]}
    services.llama-cpp = {
      enable = true;
      openFirewall = true;
      # L4T R36 drivers run CUDA <= 12.9 (via cuda_compat); unstable now defaults to 13.x.
      cudaPackages = pkgs-unstable.cudaPackages_12_9;
      settings = {
        host = "0.0.0.0";
        port = 3333;
        # Router presets: one llama-server child per section, routed by the request's "model".
        models-preset = pkgs.writeText "llama-cpp-models.ini" (lib.generators.toINIWithGlobalSection {} {
          globalSection.version = 1;
          sections = {
            "*" = {
              gpu-layers = "all";
              # Projector (mmproj-*) from the same repo, matched to the model's quantization.
              mmproj-auto = true;
              mmproj-offload = true;
              # Hide the plain cache entries that duplicate these presets in GET /models.
              dedup-cache-models = true;
              # Free weights and KV cache after 10 idle minutes; the next request reloads them.
              sleep-idle-seconds = 600;
            };

            # EmbeddingGemma 2 multimodal embeddings (text, image, audio, video) in one
            # 768-d space. Loaded at startup.
            "ggml-org/embeddinggemma-2-bf16" = {
              hf-repo = "ggml-org/embeddinggemma-2-GGUF:BF16";
              load-on-startup = true;
              embeddings = true;
              pooling = "mean";
              ctx-size = 8192;
              batch-size = 8192;
              ubatch-size = 8192;
              parallel = 1;
            };
          };
        });
        # Before loading a model, unload idle ones (LRU) so 1 GiB of memory stays free.
        models-memory-margin = 1024;
        no-webui = true;
      };
    };
    # The server randomizes its media marker per start; pin it so raw /embedding
    # requests ({"prompt_string": "<__media__>", "multimodal_data": [b64]}) stay stable.
    systemd.services.llama-cpp.environment.LLAMA_MEDIA_MARKER = "<__media__>";
    systemd.services.llama-cpp.serviceConfig = {
      # Jetson GPU nodes (/dev/nvmap, /dev/nvhost-*, /dev/nvgpu/*) are root:video 0660.
      SupplementaryGroups = ["video"];
      # Unified memory: ggml sizes the GPU from /proc/meminfo, which ProcSubset=pid hides.
      ProcSubset = lib.mkForce "all";
    };
    # </llama.cpp>

    # <networking>
    networking.firewall.enable = lib.mkForce false;
    networking.hostName = hostname;
    # Use resolved's DNS stub for separate A and AAAA queries. With nss-resolve,
    # nsncd's family-neutral lookup can return only the first mDNS family to reply.
    system.nssDatabases.hosts = lib.mkForce ["mymachines" "files" "myhostname" "dns"];
    # </networking>

    nixpkgs.config.allowUnfree = true;

    # Set time zone.
    time.timeZone = "Europe/Lisbon";

    # Users are immutable and managed by NixOS
    users.mutableUsers = false;

    # Define a user account. Don't forget to set a password with ‘passwd’.
    users.users.${username} = {
      uid = 1000;
      useDefaultShell = true;
      hashedPasswordFile = config.sops.secrets."user/password/hashed".path;
      isNormalUser = true;
      description = "Aya System3";
      extraGroups = ["wheel" "video" "docker"];
    };

    # mkHost disables security.sudo. This is the sudo-rs form of the existing rule.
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
    # </openssh>

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It‘s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "26.05"; # Did you read the comment?
  };
}
