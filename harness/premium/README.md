# Spoof Premium

Run `harness/premium/build.sh` on macOS. It compiles the production
`Shared/AdBlock/Premium.m` and `Shared/AdBlock/Protobuf.m` against the system's Foundation and
`stub/UIKit`, then rewrites a bootstrap and a customize body built the way Spotify builds them and
reads the result back.

Coverage: the Premium attributes (type, catalogue, name, financial-product, player-license and its v2,
streaming-rules emptied, on-demand, unrestricted, shuffle-eligible, ads and ad targeting off, the
expiry dates, the stripped keys) and the flag rules (capping and the time caps removed, a whole scope
removed, the playback timeout made harmless, the ads flags set false, crossfade and automix forced on
whether the server sent them or not, and every value no rule names left exactly as it was). It also
holds the two refusals: a body that is not a message answers nil so the caller passes the server's
bytes through, and a response with no attributes yet is still rewritten.

This checks the rewrite, not Spotify's reaction to it. The switch is `spotifyglass.adblock.premium`,
on unless turned off; with it off, `SGPatchBootstrap` and `SGPatchCustomize` are never called.
