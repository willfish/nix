{
  lib,
  buildGoModule,
  source,
}:
buildGoModule rec {
  pname = "mcp-remote-go";
  # flake.lock owns the revision, so the version follows the locked commit date.
  version =
    let
      d = source.lastModifiedDate;
    in
    "0.2.3-unstable-${builtins.substring 0 4 d}-${builtins.substring 4 2 d}-${builtins.substring 6 2 d}";

  src = source;
  vendorHash = "sha256-CjlrMGRHnF4B5gEsExFcr7FkL8LDukWQHhzLEm+zHBw=";
  # Explicit bearer headers must take precedence over cached interactive OAuth.
  patches = [ ./mcp-remote-go-auth.patch ];
  subPackages = [ "cmd/mcp-remote-go" ];
  env.CGO_ENABLED = 0;
  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
    "-X main.gitCommit=${source.rev}"
  ];

  doCheck = false;

  meta = {
    description = "Native stdio to remote HTTP MCP proxy";
    homepage = "https://github.com/naotama2002/mcp-remote-go";
    license = lib.licenses.mit;
    mainProgram = "mcp-remote-go";
    platforms = lib.platforms.unix;
  };
}
