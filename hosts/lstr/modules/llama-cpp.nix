{self, ...}: {
  flake.nixosModules.lstr-llama-cpp = {
    lib,
    pkgs,
    ...
  }: let
    # Router presets: one llama-server child per section, routed by the request's
    # "model" field (section name). See llama.cpp tools/server/README.md "Model presets".
    modelsPreset = pkgs.writeText "llama-cpp-models.ini" (lib.generators.toINIWithGlobalSection {} {
      globalSection.version = 1;
      sections = {
        "*" = {
          gpu-layers = "all";
          # Projector (mmproj-*) from the same repo, matched to the model's quantization.
          mmproj-auto = true;
          mmproj-offload = true;
          # Hide the plain cache entries that duplicate these presets in GET /models.
          dedup-cache-models = true;
          # Free weights and KV cache after 10 idle minutes; the next request reloads them.
          # The child process stays and keeps ~230 MiB of VRAM for its CUDA context.
          sleep-idle-seconds = 600;
        };

        # EmbeddingGemma 2 multimodal embeddings (text, image, audio, video) in one
        # 768-d space. Loaded at startup.
        "ggml-org/embeddinggemma-2-bf16" = {
          hf-repo = "ggml-org/embeddinggemma-2-GGUF:BF16";
          load-on-startup = true;
          embeddings = true;
          pooling = "mean";
          ctx-size = 8192;
          batch-size = 8192;
          ubatch-size = 8192;
          parallel = 1;
        };

        # Gemma 4 chat models (text, image, audio in; text out), Q8_0 with the Q8_0
        # projector and MTP draft heads. Loaded on first request.
        "ggml-org/gemma-4-e2b-it-q8" = gemma4 "ggml-org/gemma-4-E2B-it-GGUF:Q8_0";
        "ggml-org/gemma-4-e4b-it-q8" = gemma4 "ggml-org/gemma-4-E4B-it-GGUF:Q8_0";

        # Kokoro-82M text-to-speech (English text in, 24 kHz audio out). F32 model with its
        # only projector (mmproj-Kokoro-82M-F16), which holds the predefined voices and the
        # vocoder. English text goes through the GGUF's "tts" template (text to phonemes);
        # other languages need phonemes with "raw_prompt": true. Loaded on first request.
        # See llama.cpp docs/multimodal/tts.md#kokoro.
        "ggml-org/kokoro-82m" = {
          hf-repo = "ggml-org/Kokoro-82M-GGUF:F32";
          load-on-startup = false;
          # Default voice (American English); requests may pick another with "voice".
          tts-voice = "af_heart";
          parallel = 1;
        };

        # Qwen3-TTS 1.7B Base: clones the voice of the reference audio in each request
        # (24 kHz, 10 languages). It has no predefined voices and ignores "voice".
        # See llama.cpp docs/multimodal/tts.md#qwen3-tts.
        "ggml-org/qwen3-tts-1.7b-base-q8" = {
          hf-repo = "ggml-org/Qwen3-TTS-12Hz-1.7B-Base-GGUF:Q8_0";
          mmproj-url = "https://huggingface.co/ggml-org/Qwen3-TTS-12Hz-1.7B-Base-GGUF/resolve/main/mmproj-Qwen3-TTS-12Hz-1.7B-Base-Q8_0.gguf";
          load-on-startup = false;
          ctx-size = 4096;
          parallel = 1;
        };
      };
    });

    gemma4 = repo: {
      hf-repo = repo;
      load-on-startup = false;
      # Pinned so the router can fit E2B/E4B next to the embedder (--fit would grab all free VRAM).
      ctx-size = 32768;
      parallel = 1;
      spec-type = "draft-mtp";
    };
  in {
    imports = [self.nixosModules.llama-cpp];

    # OpenAI-compatible API on http://127.0.0.1:8090/v1, "model" selects the preset:
    #   POST /v1/embeddings        model = "ggml-org/embeddinggemma-2-bf16"
    #     text:  {"input": "task: search result | query: ..."}
    #     media: {"input": [{"content": [{"type": "image_url", "image_url": {"url": "data:image/png;base64,..."}}]}]}
    #            (also "input_audio" / "input_video" parts, as in chat requests)
    #   POST /v1/chat/completions  model = "ggml-org/gemma-4-e2b-it-q8" | "ggml-org/gemma-4-e4b-it-q8"
    #   POST /v1/audio/speech      model = "ggml-org/kokoro-82m", {"input": "...", "voice": "af_heart"}
    #                              (WAV by default; "response_format": "pcm" for raw 16-bit samples)
    #     clone:  model = "ggml-org/qwen3-tts-1.7b-base-q8", {"input": "...", "lang": "en",
    #             "speaker_ref_b64": "<base64 wav/mp3>", "speaker_ref_text": "<its transcript, optional>"}
    services.llama-cpp = {
      enable = true;
      # sm_120 only: the full default CUDA arch list multiplies build time.
      cudaCapabilities = ["12.0"];
      settings = {
        host = "127.0.0.1";
        port = 8090;
        models-preset = modelsPreset;
        # Before loading a model, unload idle ones (LRU) so 1 GiB of VRAM stays free.
        models-memory-margin = 1024;
        no-webui = true;
      };
    };

    # The server randomizes its media marker per start; pin it so raw /embedding
    # requests ({"prompt_string": "<__media__>", "multimodal_data": [b64]}) stay stable.
    systemd.services.llama-cpp.environment.LLAMA_MEDIA_MARKER = "<__media__>";
  };
}
