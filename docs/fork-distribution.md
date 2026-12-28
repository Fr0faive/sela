# Distributing this fork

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

## Change the release identity

- Choose a distinct product name and app icon. Credit Boring Notch and
  TheBoredTeam as the upstream project in the README, the notice, and About.
  Check the name and any artwork you plan to redistribute before publishing.
- Choose a reverse-DNS bundle ID under your namespace. Update the app and
  helper bundle IDs, XPC service name, URL scheme, hook guide, packaging, and
  release workflow references together. The sandbox gives the new app its own
  container. Keep the old install and its data available while you verify any
  transfer of preferences, snippets, or saved file access.
- Before publishing a fork build, set up the fork's Sparkle feed and signing
  key or turn off update checks for that build. Point download links, the
  Homebrew cask, and any release automation to the fork.
- For direct macOS distribution with Gatekeeper verification, sign with your
  Developer ID Application certificate and notarize the release. See
  [Apple's notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
  and the [Sparkle integration documentation](https://sparkle-project.org/documentation/).
