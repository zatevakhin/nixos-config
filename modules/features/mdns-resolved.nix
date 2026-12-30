{...}: {
  # Servers: announce <hostname>.local and resolve .local with systemd-resolved instead of
  # avahi. Networking stays scripted (dhcpcd hands its DNS servers to resolved).
  flake.nixosModules.mdns-resolved = {
    config,
    lib,
    ...
  }: {
    # NixOS supplies the resolve1 DNS/domain/revert rules for unprivileged dhcpcd.
    security.polkit.enable = true;
    systemd.services.dhcpcd = {
      wants = ["systemd-resolved.service" "polkit.service"];
      after = ["systemd-resolved.service" "polkit.service"];
    };

    # Use the DNS stub for separate A and AAAA queries. With nss-resolve,
    # nsncd can return only the first mDNS address family to reply.
    system.nssDatabases.hosts = lib.mkForce ["mymachines" "files" "myhostname" "dns"];

    services.resolved = {
      enable = true;
      settings.Resolve = {
        MulticastDNS = "yes";
        LLMNR = "no";
        # Keep plain resolution as with dhcpcd/resolv.conf; AdGuard validates upstream.
        DNSSEC = "no";
      };
    };

    networking.firewall.allowedUDPPorts = [5353];

    # resolved only does mDNS on links that enable it, and scripted networking cannot set
    # that per link. Enable it on physical NICs (skips lo, Docker bridges, veths, VPNs);
    # PartOf re-applies it whenever resolved restarts.
    systemd.services.mdns-links = {
      description = "Enable mDNS on physical network links";
      after = ["systemd-resolved.service" "network-online.target"];
      wants = ["network-online.target"];
      partOf = ["systemd-resolved.service"];
      wantedBy = ["multi-user.target" "systemd-resolved.service"];
      path = [config.systemd.package];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        for dev in /sys/class/net/*; do
          [ -e "$dev/device" ] || continue
          [ "$(cat "$dev/type")" = 1 ] || continue
          iface="''${dev##*/}"
          resolvectl mdns "$iface" yes || echo "Could not enable mDNS on $iface" >&2
        done
      '';
    };
  };
}
