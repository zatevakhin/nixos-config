{...}: {
  flake.nixosModules.llama-cpp = {
    config,
    lib,
    pkgs-unstable,
    ...
  }: let
    cfg = config.services.llama-cpp;
    cuda = cfg.cudaCapabilities != [];
    # "12.0" -> "120", as CMake expects.
    cudaArchitectures = lib.concatMapStringsSep ";" (lib.replaceStrings ["."] [""]) cfg.cudaCapabilities;

    # llama.cpp v1.1.1 recipe from nixpkgs master ("llama-cpp: 1.1.0 -> 1.1.1"), built with
    # this host's pkgs-unstable. Replace with pkgs-unstable.llama-cpp once that catches up.
    recipe = builtins.fetchurl {
      url = "https://raw.githubusercontent.com/NixOS/nixpkgs/4e8fb7ec6c3a95ccc65b25cf193af99e23d96366/pkgs/by-name/ll/llama-cpp/package.nix";
      sha256 = "sha256-ytc6sLl8ymdkKIin4S4mnKiFZ/E3g8S9RNPyTTu1Tks=";
    };
    llama-cpp = pkgs-unstable.callPackage recipe (
      lib.optionalAttrs cuda {cudaSupport = true;}
      // lib.optionalAttrs (cfg.cudaPackages != null) {inherit (cfg) cudaPackages;}
    );
  in {
    options.services.llama-cpp.cudaCapabilities = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = ["12.0"];
      description = ''
        Build llama.cpp with CUDA for only these compute capabilities.
        Empty keeps the nixpkgs-unstable defaults (`config.cudaSupport`).
      '';
    };

    options.services.llama-cpp.cudaPackages = lib.mkOption {
      type = lib.types.nullOr lib.types.raw;
      default = null;
      example = lib.literalExpression "pkgs-unstable.cudaPackages_12_9";
      description = ''
        CUDA package set to build llama.cpp against, for hosts whose driver cannot run
        the nixpkgs-unstable default (e.g. Jetson L4T R36). Null keeps the default.
      '';
    };

    config.services.llama-cpp.package =
      if cuda
      then
        llama-cpp.overrideAttrs (old: {
          cmakeFlags =
            builtins.filter (flag: !(lib.hasPrefix "-DCMAKE_CUDA_ARCHITECTURES:" flag)) old.cmakeFlags
            ++ ["-DCMAKE_CUDA_ARCHITECTURES:STRING=${cudaArchitectures}"];
        })
      else llama-cpp;
  };
}
