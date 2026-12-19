{self, ...}: {
  flake.nixosModules.lstr-modules = {
    pkgs,
    hostname,
    ...
  }: {
    imports = [
      self.nixosModules."${hostname}-applications"
      self.nixosModules."${hostname}-syncthing"
      self.nixosModules."${hostname}-wireguard"
      self.nixosModules."${hostname}-dnsmasq"
      self.nixosModules."${hostname}-mdns"
      self.nixosModules."${hostname}-nvidia"
      self.nixosModules."${hostname}-llama-cpp"
      self.nixosModules."${hostname}-parakeet-cpp"
    ];
  };
}
