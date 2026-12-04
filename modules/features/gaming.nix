{...}: {
  flake.nixosModules.gaming = {
    pkgs-unstable,
    pkgs,
    lib,
    ...
  }: let
    # SteamVR's vrcompositor needs CAP_SYS_NICE inside the Steam FHS sandbox.
    # Upstream bwrap refuses to start with caps when not setuid; drop that check.
    patchedBwrap = pkgs.bubblewrap.overrideAttrs (o: {
      patches = (o.patches or []) ++ [./bwrap.patch];
    });
  in {
    programs.steam = {
      enable = true;
      package = pkgs.steam.override {
        buildFHSEnv = args:
          (pkgs.buildFHSEnv.override {bubblewrap = patchedBwrap;}) (args
            // {
              extraBwrapArgs = (args.extraBwrapArgs or []) ++ ["--cap-add ALL"];
            });
      };

      remotePlay.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
      gamescopeSession.enable = true;
    };

    security.rtkit.enable = true;

    nixpkgs.overlays = [
      (self: super: {atlauncher = pkgs-unstable.atlauncher;})
    ];

    environment.systemPackages = with pkgs; [mangohud protonup-rs atlauncher];
  };
}
