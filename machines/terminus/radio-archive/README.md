# Refresh the Terminus radio archive

Run on Terminus. The refresh rebuilds the tagged library and playlists from
`/srv/media/radio-archive/audio`; keep that source tree intact.

```bash
ssh terminus
sudo bash /etc/radio-archive/refresh-library.sh --fetch
```

Omit `--fetch` to rebuild from the local copy. Look for `problems: 0`; the
refresh can continue after verification reports errors. Inspect
`/srv/media/radio-archive/work/bad_audio.txt` before retrying with `--fetch`.
Prefer the measured lengths in `work/expected_sizes.tsv` to catalog size claims.
To check local files against the upstream object's actual length:

```bash
sudo bash /etc/radio-archive/verify-remote-sizes.sh 8
```

This writes `work/remote_size_mismatch.txt` under the archive root. Keep the
worker count modest because the upstream bucket also serves the live player.

[The archive](https://terminus.taile09696.ts.net:8443/) is served over HTTPS on the tailnet.
In cliamp, open the imported station playlist (`L`), rather than playing a row
from `playlists/index.m3u`. The index points to playlists, and cliamp treats
those rows as streams. If the serving address changes, rebuild stations with
`build-stations.py --stream-base` using the new base URL.
