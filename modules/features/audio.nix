{...}: {
  flake.nixosModules.audio = {
    config,
    pkgs,
    ...
  }: {
    services.pulseaudio.enable = false;

    # `pw-jack` runs JACK clients on PipeWire without the deprecated global `jack.enable`.
    environment.systemPackages = [pkgs.pulseaudioFull config.services.pipewire.package.jack];

    services.pipewire = {
      enable = true;

      wireplumber = {
        enable = true;
        extraConfig.bluetoothEnhancements = {
          "monitor.bluez.properties" = {
            "bluez5.enable-hw-volume" = true;
            "bluez5.codecs" = [
              "sbc"
              "sbc_xq"
              "aac"
              "ldac"
              "aptx"
              "aptx_hd"
              "aptx_ll"
              "aptx_ll_duplex"
              "lc3"
              # 16 kHz Handsfree voice; without it HFP mics fall back to 8 kHz CVSD.
              "msbc"
            ];
            "bluez5.roles" = [
              "a2dp_sink"
              "a2dp_source"
              "bap_sink"
              "bap_source"
              # Handsfree-only mics (DJI Mic 3) have no other profile to connect to.
              "hfp_ag"
            ];
          };
          # Keep headphones on A2DP when an app records, instead of dropping to call quality.
          "wireplumber.settings"."bluetooth.autoswitch-to-headset-profile" = false;
        };
      };

      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };

    # Enable rtkit for PulseAudio
    security.rtkit.enable = true;
  };
}
