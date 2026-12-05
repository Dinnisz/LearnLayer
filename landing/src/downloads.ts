// Where the installers live. The one place to change when they move (for example to getlearnlayer.com/download/...).
//
// Today: the latest GitHub release of the public Dinnisz/LearnLayer-releases (installers only; the code repository
// Dinnisz/LearnLayer is private), published by Dinnisz/LearnLayer's .github/workflows/release.yml.
// The file names never change between versions, so "latest/download/<file>" always serves the newest build.
const releases = 'https://github.com/Dinnisz/LearnLayer-releases/releases';

export const downloads = {
  windows: {
    url: `${releases}/latest/download/LearnLayer-Windows-Setup.exe`,
    file: 'LearnLayer-Windows-Setup.exe',
  },
  mac: {
    url: `${releases}/latest/download/LearnLayer-Mac.dmg`,
    file: 'LearnLayer-Mac.dmg',
  },
  /** Release notes and older versions. */
  allVersions: `${releases}/latest`,
} as const;

export type Os = 'windows' | 'mac';
