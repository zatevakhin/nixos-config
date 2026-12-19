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

    # nixpkgs' llama.cpp v1.1.1 recipe (master, "llama-cpp: 1.1.0 -> 1.1.1"), built with this
    # host's pkgs-unstable and moved to upstream's latest release below. Replace with
    # pkgs-unstable.llama-cpp once nixpkgs packages it.
    recipe = builtins.fetchurl {
      url = "https://raw.githubusercontent.com/NixOS/nixpkgs/4e8fb7ec6c3a95ccc65b25cf193af99e23d96366/pkgs/by-name/ll/llama-cpp/package.nix";
      sha256 = "sha256-ytc6sLl8ymdkKIin4S4mnKiFZ/E3g8S9RNPyTTu1Tks=";
    };
    release = {
      version = "1.2.0";
      hash = "sha256-lXTHl74vx6vzPJnHvajH0CCKd9y0rUM7KJZzZm7UmmM=";
      npmDepsHash = "sha256-DTRhawes52okfj8z8F5fhrU7KeAOUoxyAcb1xaaRyiw=";
      # Upstream reads these from git; the release tarball lacks them (informational only).
      buildNumber = "13368";
      buildCommit = "7b923e6";
    };
    llama-cpp =
      (pkgs-unstable.callPackage recipe (
        lib.optionalAttrs cuda {cudaSupport = true;}
        // lib.optionalAttrs (cfg.cudaPackages != null) {inherit (cfg) cudaPackages;}
      )).overrideAttrs (old: {
        inherit (release) version npmDepsHash;
        src = pkgs-unstable.fetchFromGitHub {
          owner = "ggml-org";
          repo = "llama.cpp";
          tag = "v${release.version}";
          inherit (release) hash;
        };
        preConfigure = ''
          pushd ${old.npmRoot}
          LLAMA_BUILD_NUMBER=${release.buildNumber} npm run build
          popd
        '';
        cmakeFlags =
          builtins.filter (flag: !(lib.hasPrefix "-DLLAMA_BUILD_NUMBER:" flag || lib.hasPrefix "-DLLAMA_BUILD_COMMIT:" flag)) old.cmakeFlags
          ++ [
            "-DLLAMA_BUILD_NUMBER:STRING=${release.buildNumber}"
            "-DLLAMA_BUILD_COMMIT:STRING=${release.buildCommit}"
          ];
      });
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

    # Models (and their mmproj) come from Hugging Face at startup; without a network the
    # server falls back to whatever is cached and silently skips missing files.
    config.systemd.services.llama-cpp = lib.mkIf cfg.enable {
      wants = ["network-online.target"];
      after = ["network-online.target"];
    };
  };
}
