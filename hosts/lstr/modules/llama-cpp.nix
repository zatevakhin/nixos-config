{self, ...}: {
  flake.nixosModules.lstr-llama-cpp = {...}: {
    imports = [self.nixosModules.llama-cpp];

    # EmbeddingGemma 2 multimodal embeddings (text, image, audio, video) on the
    # RTX 5080 Laptop GPU via CUDA. All modalities share one 768-d space.
    # OpenAI-compatible: POST http://127.0.0.1:8090/v1/embeddings
    #   text:  {"input": "task: search result | query: ..."}
    #   media: {"input": [{"content": [{"type": "image_url", "image_url": {"url": "data:image/png;base64,..."}}]}]}
    #          (also "input_audio" / "input_video" parts, as in chat requests)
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
        # Load the multimodal projector from the same repo; -hf pairs it with the
        # model's quantization (mmproj-embeddinggemma-2-BF16.gguf, ~1 GB).
        mmproj-auto = true;
        mmproj-offload = true;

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

    # The server randomizes its media marker per start; pin it so raw /embedding
    # requests ({"prompt_string": "<__media__>", "multimodal_data": [b64]}) stay stable.
    systemd.services.llama-cpp.environment.LLAMA_MEDIA_MARKER = "<__media__>";
  };
}
