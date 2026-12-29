{...}: {
  flake.nixosModules.lstr-dnsmasq = {
    hostname,
    config,
    inputs,
    lib,
    ...
  }: let
    work = lib.importTOML "${inputs.notsecrets}/work/wg.toml";
  in {
    services.resolved.enable = lib.mkIf (!config.services.dnsmasq.enable) true;

    specialisation = {
      laptop.configuration = {
        system.nixos.tags = ["laptop"];
        services.dnsmasq.enable = lib.mkForce false;
      };
    };

    services.dnsmasq = {
      enable = true;
      settings = {
        listen-address = "127.0.0.1";
        server =
          (map (domain: "/${domain}/${work.peer.dns}") work.peer.search)
          ++ [
            "/lan/192.168.1.100"
            "192.168.1.100"
            "9.9.9.10"
            "1.1.1.1"
            "1.0.0.1"
          ];
        no-resolv = true;
        no-poll = true;
        cache-size = 1000;
        # Don't let an erroneous upstream AAAA NXDOMAIN hide a valid IPv4 address.
        no-negcache = true;

        dns-forward-max = 150;

        # Choose ONE of these behaviors:
        all-servers = false; # Query all at once
        # strict-order = false; # Force strict ordering
        # Default (neither): Try in order but skip known-bad servers

        # Detailed logging
        log-queries = false; # Log queries
        log-dhcp = false; # Log DHCP
        log-debug = false; # Enable debug logging
      };
    };
  };
}
