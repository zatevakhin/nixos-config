{self, ...}: {
  flake.nixosModules.desktop = {...}: {
    imports = [
      self.nixosModules.networkmanager
      self.nixosModules.mdns-avahi
      self.nixosModules.virtual-camera
      self.nixosModules.searxng
      self.nixosModules.bluetooth
      self.nixosModules.graphics
      self.nixosModules.appimage
      self.nixosModules.logitech
      self.nixosModules.printers
      self.nixosModules.flatpak
      self.nixosModules.gaming
      self.nixosModules.gnome
      self.nixosModules.gnupg
      self.nixosModules.audio
    ];
  };
}
