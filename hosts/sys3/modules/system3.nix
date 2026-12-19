{self, ...}: {
  flake.nixosModules.sys3-system3 = {
    hostname,
    username,
    config,
    pkgs,
    inputs,
    ...
  }: {
    imports = [
      self.nixosModules.oo7
      self.nixosModules.system3-secrets
      inputs.system3-latest.nixosModules.default
    ];

    sops.secrets.oo7-keyring-password = {
      sopsFile = ../../../secrets/${hostname}/oo7.yaml;
      key = "oo7_keyring_password";
      mode = "0400";
      owner = username;
    };

    # Headless Secret Service (org.freedesktop.secrets) for System3 keyring access.
    services.oo7Secrets = {
      enable = true;
      passwordFile = config.sops.secrets.oo7-keyring-password.path;
    };

    services.system3.sopsSecrets = {
      enable = true;
      sopsFile = ../../../secrets/${hostname}/system3.yaml;
      secrets = {
        "llm/zai" = "llm/zai";
        "im/telegram/token" = "im/telegram/token";
        "xmpp/account-password" = "im/xmpp/account-password";
      };
    };

    # User service so it can reach aya's Secret Service. Providers are OCI
    # images only; API keys stay in the keyring, not in this store path.
    services.system3.userService = {
      enable = true;
      package = inputs.system3-latest.packages.${pkgs.stdenv.hostPlatform.system}.system3.overrideAttrs (old: {
        cargoBuildFeatures = (old.cargoBuildFeatures or []) ++ ["builtin-xmpp"];
      });
      user = username;
      linger = true;
      checkSecretStore = true;
      openGraphUiFirewall = true;
      openRemoteStagesFirewall = true;
      settings = {
        logging.stderr = true;
        querymt = {
          update_models_registry = true;
          providers = [
            {
              name = "openai";
              path = "oci://ghcr.io/querymt/openai:latest";
            }
            {
              name = "anthropic";
              path = "oci://ghcr.io/querymt/anthropic:latest";
            }
            {
              name = "xai";
              path = "oci://ghcr.io/querymt/xai:latest";
            }
            {
              name = "zai";
              path = "oci://ghcr.io/querymt/zai:latest";
            }
            {
              name = "codex";
              path = "oci://ghcr.io/querymt/codex:latest";
            }
          ];
        };
        graph_ui = {
          enabled = true;
          host = "0.0.0.0";
          port = 8088;
        };
        remote_stages = {
          enabled = true;
          host_name = hostname;
          listen = "/ip4/0.0.0.0/tcp/39100";
          identity_file = "data://remote-stage-identity.key";
        };
        pipelines = [
          {
            id = "orchestrator";
            path = "data://pipelines/orchestrator.toml";
            autorun = true;
          }
          {
            id = "memory";
            path = "data://pipelines/memory.toml";
            autorun = true;
          }
        ];
      };
    };
  };
}
