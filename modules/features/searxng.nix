{...}: {
  flake.nixosModules.searxng = {
    pkgs,
    pkgs-unstable,
    lib,
    ...
  }: let
    secretFile = "/var/lib/searx-secret/secret.env";
  in {
    services.searx = {
      enable = true;

      # nixpkgs still ships searxng from 2026-10-25. Newer upstream disables brave web
      # (results now use cloaked /go/v1 URLs) and sends general.contact_url in the
      # wikidata User-Agent, without which Wikimedia answers 403.
      # Based on pkgs-unstable: the 26.05 recipe predates the httpx -> curl_cffi switch.
      # Drop this override once nixpkgs moves past it.
      package = pkgs-unstable.searxng.overrideAttrs {
        version = "0-unstable-2026-12-04";
        src = pkgs.fetchFromGitHub {
          owner = "searxng";
          repo = "searxng";
          rev = "e734a72f5e87de5ab424006fb40b745c93dc9bbe";
          hash = "sha256-bxt8t7FR84RqyTl5+PpPn8y934FTH6arfmRJ+O+Tycg=";
        };
        # Upstream pins newer releases (e.g. python-dateutil 3) than nixpkgs has.
        postPatch = ''
          sed -i -E 's/[=<>!~]=.*$//' requirements.txt
        '';
      };

      environmentFile = secretFile;
      settings = {
        # Wikimedia rejects requests (HTTP 403) without contact info in the User-Agent.
        general.contact_url = "https://github.com/zatevakhin/nixos-config";
        server = {
          port = 8080;
          bind_address = "0.0.0.0";
          # Substituted from environmentFile by searx-init.
          secret_key = "$SEARXNG_SECRET_KEY";
        };
        search.formats = ["html" "json"];
        # Merged by name into upstream defaults (use_default_settings).
        engines = [
          # DuckDuckGo answers every request from this IP with its "anomaly" CAPTCHA.
          {
            name = "duckduckgo";
            disabled = true;
          }
          # Independent index; upstream marks it inactive because of an occasional
          # proof-of-work CAPTCHA, but it answers fine from here.
          {
            name = "mojeek";
            inactive = false;
            disabled = false;
          }
        ];
      };
    };

    # Per-host random secret_key, generated once and kept out of the Nix store.
    systemd.services.searx-secret = {
      description = "Generate SearXNG secret key";
      wantedBy = ["searx-init.service"];
      before = ["searx-init.service"];
      unitConfig.ConditionPathExists = "!${secretFile}";
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "searx-secret";
        StateDirectoryMode = "0700";
        UMask = "0077";
      };
      script = ''
        echo "SEARXNG_SECRET_KEY=$(${lib.getExe pkgs.openssl} rand -hex 32)" > ${secretFile}
      '';
    };
  };
}
