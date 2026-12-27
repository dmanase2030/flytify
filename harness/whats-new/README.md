# What's new harness

The What's new sheet (`App/WhatsNew/WhatsNew.m`) and the install check (`Environment.m`) on the
simulator, over a plain screen standing in for Home. `build.sh` writes CHANGELOG.md's section for
the version it builds (0.20.0 by default, upstream's sections allowed) into the generated notes
header, so the sheet has lines; the tweak's next make writes its own version's back.

    ./build.sh [version]
    xcrun simctl install <udid> build/WhatsNewHarness.app
    xcrun simctl launch <udid> com.vitrine.whatsnewharness [whatsnew | environment]

`whatsnew` puts the sheet up. `environment` loads a stand-in `EeveeSpotify.dylib` from the app and
runs the install check, which finds it and the harness's own version (1.0, not Spotify's) and says
both in one alert about five seconds in.
