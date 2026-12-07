let
  alias = "qwen3.8-flash-next";
  context = 262144;
  port = 8080;
  modelFile = "Qwen3.8-FN-UD-IQ4_XS.basalt";
  sizeGb = 97.65;
  memoryBytes = 108 * 1024 * 1024 * 1024;
in
{
  id = "${alias}.basalt.256k.rtx-5090-32gb";
  name = "Qwen3.8-Flash-Next (Basalt)";
  family = "qwen";
  format = "Basalt · UD-IQ4_XS";
  engine = "basalt";
  servedName = alias;
  inherit sizeGb;
  cards = 1;
  # Strata 0.2.22 supplies the CUDA 13 libraries and Python used by Basalt.
  image = "ghcr.io/niko1221/strata@sha256:bd66d4d33ddb896274c72d2fc05a425670f544e1506afa5401621f6d5b6c70ca";
  minDriver = "580.65";
  weights = [
    {
      repository = "jesdga/Qwen3.8-Flash-Next-Basalt";
      revision = "ba4f945556ceab750076bdbea8b1b3a7b8bf34a8";
      inherit sizeGb;
      layout = "dir";
      mountPath = "/models";
      files = modelFile;
    }
  ];
  scratch = null;
  launch = {
    entrypoint = "/app/bin/basalt";
    arguments = [
      "serve"
      "/models/${modelFile}"
      "--python"
      "/opt/strata/terminal/python/bin/python3"
      "--alias"
      alias
      "--max-context"
      (toString context)
      "--kv"
      "int8"
      "--kv-resident"
      "32768"
      "--vram-reserve-mib"
      "5632"
      "--ram-reserve-mib"
      "8192"
      "--max-running"
      "1"
      # The isolated engine network is reachable only by the gateway, which
      # authenticates clients and makes keyless upstream requests.
      "--host"
      "0.0.0.0"
      "--allowed-host"
      "engine"
      "--port"
      (toString port)
    ];
    environment.LD_LIBRARY_PATH = "/opt/strata/components/engine/0.1.69-linux-x86_64-cuda-cuda13";
    inherit port;
    shm = "2g";
    resources = {
      inherit memoryBytes;
      memorySwapBytes = memoryBytes;
      memlockUnlimited = true;
    };
  };
  serving = {
    ctxTokens = context;
    kvTokens = context;
  };
  capabilities = {
    chat = true;
    reasoning = true;
    tools = true;
    vision = false;
  };
  needs = {
    host_ram_gb = 96;
    disk_gb = 98;
    fast_storage = "nvme";
  };
}
