{...}: {
  # Desktops: GNOME and printing already run avahi. Let it resolve <host>.local through NSS
  # and announce this host's addresses. Hosts set services.avahi.allowInterfaces to their
  # LAN interfaces, so Docker bridges, veths and VPN tunnels are never announced.
  flake.nixosModules.mdns-avahi = {...}: {
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      publish = {
        enable = true;
        addresses = true;
      };
    };
  };
}
