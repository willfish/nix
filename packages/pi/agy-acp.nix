{
  antigravity-cli,
  fetchurl,
  lib,
  runCommand,
}:
let
  version = "0.2.9";
  empty = "''";
  src = fetchurl {
    url = "https://registry.npmjs.org/pi-agy-acp/-/pi-agy-acp-${version}.tgz";
    hash = "sha512-XSUjL8WlDePqksJcTTYfy4i3xy+U+Ud8GLeTxS5ND7bzVJzm3Cei6UlL5kIIWuzj2GoJHJYJ51n/buqHituIww==";
  };
in
runCommand "pi-agy-acp-${version}" { } ''
  mkdir -p "$out"
  tar -xzf ${src} -C "$out" --strip-components=1

  # Default to the packaged agy executable so headless/systemd callers do not
  # depend on PATH; PI_AGY_COMMAND still overrides it when set.
  substituteInPlace "$out/index.ts" \
    --replace-fail "command: process.env.PI_AGY_COMMAND || ${empty}," \
      "command: process.env.PI_AGY_COMMAND || '${lib.getExe antigravity-cli}',"
''
