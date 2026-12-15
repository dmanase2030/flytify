#!/bin/sh
# Fails if the removed Premium spoofer (SGPremium) or its hooks (SPTPremiumService) are in the source tree.
# Run by tweak-lint on every pipeline. The built IPA is checked the same way by scripts/validate-ipa.py.
cd "$(dirname "$0")/.." || exit 1
status=0
files=$(find tweak extension plist Makefile -iname '*SGPremium*' 2>/dev/null)
if [ -n "$files" ]; then echo "premium: spoofer files present:" >&2; echo "$files" >&2; status=1; fi
hits=$(grep -rIlE 'SGPremium|SPTPremiumService' tweak extension plist Makefile 2>/dev/null)
if [ -n "$hits" ]; then echo "premium: SGPremium/SPTPremiumService referenced in:" >&2; echo "$hits" >&2; status=1; fi
[ "$status" = 0 ] && echo "premium: no SGPremium or SPTPremiumService in the source tree"
exit $status
