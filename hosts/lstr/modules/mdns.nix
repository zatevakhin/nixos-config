{...}: {
  flake.nixosModules.lstr-mdns = {...}: {
    # Announce <host>.local only on the real LAN links, never on Docker bridges or VPN tunnels.
    services.avahi.allowInterfaces = ["eth0" "eth1" "eth2" "wlp195s0"];
  };
}
