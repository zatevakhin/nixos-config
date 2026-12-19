{...}: {
  flake.nixosModules.flkr-mdns = {...}: {
    # Announce <host>.local only on the real LAN links, never on Docker bridges or VPN tunnels.
    services.avahi.allowInterfaces = ["eno1" "enp12s0" "wlp9s0"];
  };
}
