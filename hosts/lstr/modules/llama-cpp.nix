{self, ...}: {
  flake.nixosModules.lstr-llama-cpp = {...}: {
    imports = [self.nixosModules.llama-cpp];

    # EmbeddingGemma 2 embeddings on the RTX 5080 Laptop GPU via CUDA.
    # OpenAI-compatible: POST http://127.0.0.1:8090/v1/embeddings
    services.llama-cpp = {
      enable = true;
      # sm_120 only: the full default CUDA arch list multiplies build time.
      cudaCapabilities = ["12.0"];
      settings = {
        host = "127.0.0.1";
        port = 8090;

        hf-repo = "ggml-org/embeddinggemma-2-GGUF";
        hf-file = "embeddinggemma-2-BF16.gguf";
        alias = "ggml-org/embeddinggemma-2-bf16";
        # Text embeddings only; skip the ~1 GB multimodal projector.
        no-mmproj = true;

        embeddings = true;
        pooling = "mean";
        ctx-size = 8192;
        batch-size = 8192;
        ubatch-size = 8192;
        parallel = 1;
        gpu-layers = "all";
        no-webui = true;
      };
    };
  };
}
