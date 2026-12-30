{...}: {
  flake.nixosModules.ha-adguard = {
    config,
    lib,
    username,
    pkgs,
    ...
  }: let
    ADGUARD_DNS_PORT = 53;
    HOME_DOMAIN = "homeworld.lan";
    # systemd-resolved (mdns-resolved) answers .local via mDNS for AdGuard on this address.
    MDNS_RESOLVER = "127.0.0.1:5335";
  in {
    assertions = [
      {
        assertion = config.services.resolved.enable;
        message = "ha-adguard needs systemd-resolved for .local lookups; import mdns-resolved.";
      }
    ];

    # AdGuard owns port 53, so resolved's stub on 127.0.0.53 goes; it listens on
    # MDNS_RESOLVER instead. Send host queries through the local AdGuard,
    # which forwards only .local to that listener.
    services.resolved.settings.Resolve = {
      DNSStubListener = "no";
      DNSStubListenerExtra = MDNS_RESOLVER;
    };
    environment.etc."resolv.conf".source = lib.mkForce (pkgs.writeText "resolv.conf" "nameserver 127.0.0.1\n");

    networking.firewall.allowedTCPPorts = [ADGUARD_DNS_PORT];
    networking.firewall.allowedUDPPorts = [ADGUARD_DNS_PORT];

    services.adguardhome = {
      enable = true;
      mutableSettings = false;
      openFirewall = true;
      host = "0.0.0.0";
      port = 3000;
      settings = {
        # TODO: Configure auth.

        language = "en";
        theme = "auto";
        querylog.interval = "168h";

        # nss-mdns checks for a unicast local zone before trying multicast.
        # Answer only the apex SOA probe here; resolved handles host lookups.
        user_rules = ["|local|$dnstype=SOA,dnsrewrite=NOERROR;;"];

        dns = {
          ratelimit = 300;
          port = ADGUARD_DNS_PORT;
          fallback_dns = [
            "1.1.1.1"
            "1.0.0.1"
            "8.8.8.8"
            "8.8.4.4"
          ];

          bootstrap_dns = [
            "9.9.9.10"
            "149.112.112.10"
            "2620:fe::10"
            "2620:fe::fe:10"
          ];
          upstream_mode = "load_balance";
          fastest_timeout = "1s";
          upstream_dns = [
            # <host>.local over mDNS, through systemd-resolved on this host.
            "[/local/]${MDNS_RESOLVER}"
            "https://dns.cloudflare.com/dns-query"
            "https://dns.google/dns-query"
            "9.9.9.10"
            "149.112.112.10"
            "2620:fe::10"
            "2620:fe::fe:10"
          ];
          enable_dnssec = true;
          anonymize_client_ip = false;
        };
        filters = [
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
            name = "AdGuard DNS filter";
          }
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_2.txt";
            name = "AdGuard Default Blocklist";
          }
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_12.txt";
            name = "Dandelion Sprout's Anti-Malware List";
          }
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_27.txt";
            name = "OISD Blocklist Big";
          }
          {
            enabled = true;
            url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_30.txt";
            name = "Phishing URL Blocklist (PhishTank and OpenPhish)";
          }
        ];
        filtering = {
          safe_search.enabled = false;
          blocking_mode = "default";
          # TODO: Need to define services files and IP mapping somewhere.
          rewrites =
            [
              # <machines>
              {
                domain = "router.lan";
                answer = "192.168.1.1";
                enabled = true;
              }
              {
                domain = "aeon.lan"; # Floating IP for AdGuard, Traefik, Step-CA and Glance.
                answer = "192.168.1.100";
                enabled = true;
              }
              {
                domain = "mnhr.lan";
                answer = "192.168.1.10";
                enabled = true;
              }
              # </machines>
            ]
            ++
            # resolved synthesizes its own .local answer from all addresses,
            # including Docker bridges. Serve only the LAN address on either owner.
            (lib.concatMap (zone: [
              {
                domain = "sapr.${zone}";
                answer = "192.168.1.11";
                enabled = true;
              }
              {
                domain = "arar.${zone}";
                answer = "192.168.1.12";
                enabled = true;
              }
            ]) ["lan" "local"])
            ++
            # Hosts that announce themselves over mDNS: <host>.lan follows <host>.local, so
            # addresses never go stale. NAS hosts above stay static (they serve DNS and the VIP).
            (map (host: {
                domain = "${host}.lan";
                answer = "${host}.local";
                enabled = true;
              }) [
                "lstr"
                "flkr"
                "klbr"
                "sys3"
                "stcr"
                "eulr"
              ])
            ++
            # Machine: AEON (Floating IP)
            (map (service: {
                domain = "${service}.${HOME_DOMAIN}";
                answer = "aeon.lan";
                enabled = true;
              }) [
                "adguard"
                "step-ca"
                "glance"
                "traefik"
              ])
            ++
            # Machine: MNHR
            (map (service: {
                domain = "${service}.${HOME_DOMAIN}";
                answer = "mnhr.lan";
                enabled = true;
              }) [
                "syncthing-mnhr"
                "traefik-mnhr"
              ])
            ++
            # Machine: SAPR
            (map (service: {
                domain = "${service}.${HOME_DOMAIN}";
                answer = "sapr.lan";
                enabled = true;
              }) [
                "wg"
                "vw"
                "abs"
                "stump"
                "immich"
                "forgejo"
                "linkding"
                "jellyfin"
                "navidrome"
                "syncthing-sapr"
                "traefik-sapr"
                # *arr
                "seerr"
                "radarr"
                "sonarr"
                "bazarr"
                "lidarr"
                "readarr"
                "prowlarr"
                "qbittorrent"
              ])
            ++
            # Machine: ARAR
            (map (service: {
                domain = "${service}.${HOME_DOMAIN}";
                answer = "arar.lan";
                enabled = true;
              }) [
                "books"
                "paperless"
                "syncthing-arar"
                "traefik-arar"
              ]);
        };
      };
    };
  };
}
