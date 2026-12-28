# Distributing Sela

This fork retains the GNU GPL version 3 and the original contributors' notices.
Keep the original [LICENSE](../LICENSE), the dated [fork notice](../NOTICE),
[third-party notices](../THIRD_PARTY_LICENSES), and
[pinned Swift package notices](../SWIFTPM_LICENSES) with each distribution.
The DMG builder includes these files in its **Licenses** folder. Add the same
files alongside any app archive you distribute separately. Update the fork
notice when you make release changes and refresh the package notices when
you update `Package.resolved`.

## Publish the source that matches the binary

Tag the revision used to build the app. On the same release page as the DMG,
provide a direct download for the Corresponding Source at no additional
charge, with clear directions next to the binary. Include the preferred
source for making changes, the Xcode project, dependency pins, and the scripts
and other material needed to build and install that release. Verify source
revisions for embedded prebuilt components, such as MediaRemoteAdapter and
the binary Swift packages, and make any required source and notices accessible.
An archive of the repository is sufficient only if it contains or is
accompanied by the required material for the actual build.

See [GPLv3 sections 4–6](https://gcc.gnu.org/onlinedocs/libstdc%2B%2B/manual/manual/appendix_gpl.html)
for the terms on conveying source and binaries.

## Sela release identity

- The app bundle ID is `io.github.fr0faive.sela` and the XPC service is
  `io.github.fr0faive.sela.helper`. Sela uses the `sela` URL scheme. Its
  sandbox has a separate container from Boring Notch. Keep the old install
  available when transferring existing preferences, snippets, or saved file access.
- Sela ships with automatic updates disabled until `SUFeedURL` and
  `SUPublicEDKey` are configured in `boringNotch/Info.plist`. Use a feed such
  as `https://fr0faive.github.io/boring.notch/sela-appcast.xml` once Pages
  is set up, and the public Sparkle key that matches the fork's release
  signing key. The earlier Boring Notch appcast is retained for reference.
- GitHub Actions creates `Sela.dmg` and `Sela-nightly.dmg`. Homebrew publishing
  is optional and uses `HOMEBREW_TAP_NAME` to select a tap owned by the fork's
  repository owner.
- For direct macOS distribution with Gatekeeper verification, sign with your
  Developer ID Application certificate and notarize the release. See
  [Apple's notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
  and the [Sparkle integration documentation](https://sparkle-project.org/documentation/).
