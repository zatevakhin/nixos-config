{self, ...}: let
  recipe = {
    lib,
    fetchFromGitHub,
    cmake,
    ninja,
    autoAddDriverRunpath,
    # Match the CUDA 13.2 API supported by lstr's NVIDIA 595 driver.
    cudaPackages_13_2,
  }: let
    cudaPackages = cudaPackages_13_2;
  in
    cudaPackages.backendStdenv.mkDerivation {
      pname = "parakeet-cpp";
      version = "0.5.0-unstable-2026-11-25";

      src = fetchFromGitHub {
        owner = "mudler";
        repo = "parakeet.cpp";
        rev = "01abde80dd018570f7590bf59fcb46a495e8c0c2";
        fetchSubmodules = true;
        hash = "sha256-imig1MGZagTjkN5DTgqQaUXQyyM7prD0CEJl8vdrpC8=";
      };

      strictDeps = true;
      nativeBuildInputs = [cmake ninja autoAddDriverRunpath cudaPackages.cuda_nvcc];
      buildInputs = with cudaPackages; [cccl cuda_cudart libcublas];

      postPatch = ''
        # Upstream applies these at configure time, but the fetched tree has no .git.
        for p in third_party/ggml-patches/*.patch; do
          patch -d third_party/ggml -p1 < "$p"
        done
        rm scripts/apply_ggml_patches.sh

        # Upstream only supplies install rules for ggml, not its executables.
        echo 'install(TARGETS parakeet-cli parakeet-server RUNTIME DESTINATION bin)' >> CMakeLists.txt
      '';

      cmakeFlags = [
        (lib.cmakeBool "PARAKEET_GGML_CUDA" true)
        (lib.cmakeBool "GGML_NATIVE" false)
        (lib.cmakeBool "PARAKEET_BUILD_CLI" true)
        (lib.cmakeBool "PARAKEET_BUILD_SERVER" true)
        (lib.cmakeFeature "CMAKE_INSTALL_RPATH" "${placeholder "out"}/lib")
        # RTX 5080 Laptop GPU: compute capability 12.0.
        (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "120")
      ];

      meta = {
        description = "Local speech recognition and speaker diarization with CUDA";
        homepage = "https://github.com/mudler/parakeet.cpp";
        license = lib.licenses.mit;
        mainProgram = "parakeet-cli";
        platforms = ["x86_64-linux"];
      };
    };
in {
  flake.packages.x86_64-linux.parakeet-cpp = self.nixosConfigurations.lstr.pkgs.callPackage recipe {};

  flake.nixosModules.lstr-parakeet-cpp = {pkgs, ...}: {
    environment.systemPackages = [(pkgs.callPackage recipe {})];
  };
}
