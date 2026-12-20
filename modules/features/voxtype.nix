{inputs, ...}: {
  flake.nixosModules.voxtype = {
    config,
    username,
    pkgs,
    lib,
    ...
  }: let
    voxtype = config.programs.voxtype.package;
    ydotoolSocket = config.environment.variables.YDOTOOL_SOCKET;

    # Cohere Transcribe (transcribe.cpp GGUF) from the Voxtype model mirror; the hash is
    # the one `voxtype setup` verifies (src/setup/model.rs, v1.3.2). Q8_0 is the reference
    # quantization (2.4 GB); upstream's default is Q4_K_M (1.6 GB).
    cohereModel = pkgs.fetchurl {
      name = "cohere-transcribe-03-2026-Q8_0.gguf";
      url = "https://models.voxtype.io/cohere/cohere-transcribe-03-2026-q8_0-gguf/cohere-transcribe-03-2026-Q8_0.gguf";
      sha256 = "931916663432fd895423a4291a8400221802b288967ca2d435fc5e3141c9e71e";
    };
  in {
    imports = [inputs.voxtype.nixosModules.default];

    programs.voxtype = {
      enable = true;
      package = lib.mkDefault inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };

    # GNOME does not support wtype's virtual-keyboard protocol.
    programs.ydotool.enable = true;
    users.users.${username}.extraGroups = [config.programs.ydotool.group];

    home-manager.sharedModules = [
      ({...}: {
        imports = [inputs.voxtype.homeManagerModules.default];

        programs.voxtype = {
          enable = true;
          package = voxtype;
          # Cohere is set through settings: the upstream module's `engine` option and
          # `model.name` (Whisper downloads only) don't know about it yet.
          model.name = null;
          service.enable = true;
          settings = {
            engine = lib.mkDefault "cohere";
            cohere = {
              model = lib.mkDefault "${cohereModel}";
              gguf_backend = lib.mkDefault "auto";
              # Cohere has no auto-detection; one of its 14 ISO 639-1 codes.
              language = lib.mkDefault "en";
              # Load the model per dictation and free GPU memory afterwards.
              on_demand_loading = lib.mkDefault true;
            };
            hotkey.enabled = false;
            whisper.language = lib.mkDefault "auto";
            audio = {
              # Long dictations: Cohere splits audio into <=35 s chunks; ~3.8 MB RAM per minute.
              max_duration_secs = 180;
              # Lower playing media while recording instead of talking over it.
              duck_media = true;
              feedback = {
                enabled = true;
                theme = "subtle";
                volume = 0.5;
              };
            };
            # Keep every dictation (~/.local/share/voxtype/history) so text that went to the
            # wrong window can be found or re-sent (`voxtype history`, `voxtype paste-last`).
            # exclude_apps cannot work on GNOME (the focused app is unknown); pause history instead.
            history.enabled = true;
            # Names the model consistently spells differently (case-insensitive, whole words).
            text.replacements = {
              "Victor" = "Viktor";
            };
            osd.enabled = false;
            output = {
              # Clipboard paste preserves Unicode with GNOME's ydotool backend.
              mode = "paste";
              paste_keys = "shift+insert";
              fallback_to_clipboard = true;
              notification = {
                on_recording_start = false;
                on_recording_stop = false;
                on_transcription = false;
              };
            };
          };
        };

        systemd.user.services.voxtype.Service.Environment = [
          "YDOTOOL_SOCKET=${ydotoolSocket}"
        ];

        dconf.settings = {
          "org/gnome/settings-daemon/plugins/media-keys".custom-keybindings = [
            "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/voxtype/"
          ];
          "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/voxtype" = {
            binding = "<Super><Alt>v";
            command = "${lib.getExe voxtype} record toggle";
            name = "Voxtype dictation";
          };
        };
      })
    ];
  };
}
