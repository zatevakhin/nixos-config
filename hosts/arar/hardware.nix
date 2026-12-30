{...}: {
  flake.nixosModules.arar-hardware = {
    lib,
    inputs,
    hostname,
    modulesPath,
    ...
  }: let
    devices = (lib.importTOML "${inputs.notsecrets}/default.toml").devices.${hostname};
  in {
    imports = [
      (modulesPath + "/installer/scan/not-detected.nix")
    ];

    boot = {
      # Keep generation 143's kernel until the Pi 6.18 build works with glibc 2.44 headers.
      kernelPackages = let
        pi = inputs.nixpkgs-rpi.legacyPackages.aarch64-linux;
      in
        pi.linuxPackagesFor (pi.callPackage "${inputs.nixos-hardware}/raspberry-pi/common/kernel.nix" {rpiVersion = 4;});
      initrd.availableKernelModules = ["xhci_pci" "usbhid" "usb_storage"];
      loader = {
        grub.enable = false;
        generic-extlinux-compatible.enable = true;
      };
    };

    # The pinned package predates the target and buildDTBs metadata used by 26.11.
    system.boot.loader.kernelFile = "Image";
    hardware.deviceTree.enable = true;
    hardware.raspberry-pi.firmware = {
      enable = true; # stage firmware + DTB + config.txt onto /boot/firmware
      uboot.enable = true; # default path: U-Boot + generic-extlinux-compatible
    };

    environment.etc.crypttab.text = ''
      ${devices.luks.archive-a.name} UUID=${devices.luks.archive-a.uuid} /root/btrfs-${devices.luks.archive-a.uuid}.keyfile luks
      ${devices.luks.archive-b.name} UUID=${devices.luks.archive-b.uuid} /root/btrfs-${devices.luks.archive-b.uuid}.keyfile luks
    '';

    boot.initrd.kernelModules = [];
    boot.extraModulePackages = [];

    fileSystems = {
      "/" = {
        device = "/dev/disk/by-label/NIXOS_SD";
        fsType = "ext4";
        options = ["noatime"];
      };

      "/var/lib/docker" = {
        device = "/dev/disk/by-uuid/${devices.open.storage.uuid}";
        fsType = "btrfs";
        options = ["rw" "relatime" "ssd" "space_cache=v2" "compress=zstd" "subvol=@docker"];
      };
      "/mnt/storage/downloads" = {
        device = "/dev/disk/by-uuid/${devices.open.storage.uuid}";
        fsType = "btrfs";
        options = ["rw" "relatime" "ssd" "space_cache=v2" "compress=zstd" "subvol=@downloads"];
      };
      "/mnt/storage/books" = {
        device = "/dev/disk/by-uuid/${devices.open.storage.uuid}";
        fsType = "btrfs";
        options = ["rw" "relatime" "ssd" "space_cache=v2" "compress=zstd" "subvol=@books"];
      };
      "/mnt/storage/syncthing" = {
        device = "/dev/disk/by-uuid/${devices.open.storage.uuid}";
        fsType = "btrfs";
        options = ["rw" "relatime" "ssd" "space_cache=v2" "compress=zstd" "subvol=@syncthing"];
      };
    };

    # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
    # (the default) this is the recommended approach. When using systemd-networkd it's
    # still possible to use this option, but it's recommended to use it in conjunction
    # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
    networking.useDHCP = lib.mkDefault true;

    nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
    hardware.enableRedistributableFirmware = true;
  };
}
