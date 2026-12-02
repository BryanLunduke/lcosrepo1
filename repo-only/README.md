# Overlay-only debs for the lcos-beta suite

These packages are published in `apt/pool-beta/` (the lcos-beta suite) but are
**not** seeded on the ISO (`lcos-live` `config/packages.chroot`). They let a
Beta install add or keep a package the image no longer ships.

`stage-lcos-beta.sh` verifies `SHA256SUMS` and copies every `*.deb` here into
`pool-beta/`. Nothing here is ever placed in `apt/pool/` (the excalibur suite).

Current extras (editor 2026-12-02): keep Lunduke City 1 in the 1.1 repo after
City 2 replaced it on the ISO.

| Package | Version | SHA256 |
|---|---|---|
| lunduke-city | 1.1.0-1 | 5628acb64756f6c0a3a6150b37a792a0972d749c1aad3cc50159a57f56cffb6f |
