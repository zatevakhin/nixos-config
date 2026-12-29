{...}: {
  flake.nixosModules.mt7925-firmware = {
    lib,
    pkgs,
    ...
  }: let
    # 20261224 causes MT7925 Bluetooth WMT timeouts on boot. Drop this pin once
    # a newer release passes cold-boot Bluetooth and Wi-Fi checks on lstr.
    # https://discuss.cachyos.org/t/solved-workaround-bluetooth-broken-after-2026-12-27-update-mediatek-mt7925-linux-firmware-20261224-2/40786
    src = pkgs.fetchFromGitLab {
      owner = "kernel-firmware";
      repo = "linux-firmware";
      tag = "20261124";
      hash = "sha256-7iWet8RejUgm9L2oiZkUiWoW7NvtKZ+fBaVDFgGLcnM=";
    };
  in {
    hardware.firmware = lib.mkBefore [
      (pkgs.runCommand "mt7925-firmware-20261124" {} ''
        mkdir -p "$out/lib/firmware/mediatek"
        cp -r ${src}/mediatek/mt7925 "$out/lib/firmware/mediatek/"
      '')
    ];
  };
}
