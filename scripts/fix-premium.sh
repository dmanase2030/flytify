#!/usr/bin/env bash
# Checks that the Spoof Premium chain is whole. It used to write tweak/Sources/Core/SGPremium.{h,x}
# into place; those files are gone, and the chain is now the rewrite in
# tweak/Sources/Shared/AdBlock/Premium.m plus the client hooks beside it. This script only reports, so
# running it can never put an older copy back over the current one.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fails=0
check() { # check <file> <pattern> <what>
    if grep -q "$2" "$1" 2>/dev/null; then
        echo "ok    $3"
    else
        echo "FAIL  $3  ($1: no '$2')"
        fails=$((fails + 1))
    fi
}

check tweak/Sources/Shared/AdBlock/Premium.m 'NSData \*SGPatchCustomize' 'the customize rewrite is real'
check tweak/Sources/Shared/AdBlock/Premium.m 'NSData \*SGPatchBootstrap' 'the bootstrap rewrite is real'
check tweak/Sources/Shared/AdBlock/Premium.m 'BOOL SGFakePremiumOn' 'the switch accessor exists'
check tweak/Sources/Shared/AdBlock/AdNetwork.x 'premium = SGFakePremiumOn' 'the network layer runs while it is on'
check tweak/Sources/Shared/AdBlock/PremiumHooks.x 'SGFakePremiumOn()' 'the client hooks read the switch'
check tweak/Sources/Shared/AdBlock/Crossfade.x 'SGFakePremiumOn()' 'crossfade follows it'
check tweak/Sources/Shared/AdBlock/RadioModes.m 'SGFakePremiumOn()' 'radio shuffle and repeat follow it'
check tweak/Sources/Shared/AutoMix/AutoMix.x 'SGFakePremiumOn()' 'AutoMix follows it'
check tweak/Sources/Shared/AdBlock/AdBlockSettings.m 'Spoof Premium' 'the switch is on the settings page'

if [[ -e tweak/Sources/Core/SGPremium.x || -e tweak/Sources/Core/SGPremium.h ]]; then
    echo "FAIL  the old Core/SGPremium files are back; delete them, they are not built from"
    fails=$((fails + 1))
fi

if [[ $fails -ne 0 ]]; then
    echo "== $fails check(s) failed"
    exit 1
fi

echo "== the Spoof Premium chain is whole"
echo "== next: make -C tweak package   (or make release for an IPA)"
