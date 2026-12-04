{inputs, ...}: {
  flake.nixosModules.lstr-applications = {
    pkgs,
    pkgs-unstable,
    ...
  }: {
    environment.systemPackages = with pkgs; [
      ungoogled-chromium # used for development only
      keepassxc
      mumble
      godot
      rnote

      (import inputs.nixpkgs-otelite {inherit (pkgs.stdenv.hostPlatform) system;}).otelite
      pkgs-unstable.glab
      nmap
      sqlite
      (pkgs.callPackage ../../../flakes/omnigraph/package.nix {}).omnigraph-cli
      yt-dlp
    ];
  };
}
