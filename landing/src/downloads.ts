// Where the app is downloaded from. The one place to change when that moves.
//
// Windows: the Microsoft Store, which signs and updates the app (the direct installer has no signature, so Windows warns).
// Mac: the latest GitHub release of the public Dinnisz/LearnLayer-releases (installers only; the code repository
// Dinnisz/LearnLayer is private), published by Dinnisz/LearnLayer's .github/workflows/release.yml.
// The file names never change between versions, so "latest/download/<file>" always serves the newest build.
const releases = 'https://github.com/Dinnisz/LearnLayer-releases/releases';

export const downloads = {
  windows: {
    url: 'https://apps.microsoft.com/detail/9PDJ0SD7V58N',
    /** No file of ours: the button opens the Store page. */
    file: null,
  },
  mac: {
    url: `${releases}/latest/download/LearnLayer-Mac.dmg`,
    file: 'LearnLayer-Mac.dmg',
  },
  /** Release notes and older versions. */
  allVersions: `${releases}/latest`,
} as const;

export type Os = 'windows' | 'mac';
