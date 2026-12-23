/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.357",
  integrity: {
    "darwin-arm64": "sha512-GUIau2PIdq1YilyprFHsCCdf+xNDhT7ECeo0IqLFrFgjAmL1Hh/rReQotO0nsJbWCZrzwJE88BE1pKdmnJDdyw==",
    "darwin-x64": "sha512-l4uyIbdqRWEjCq1Dtl6maDOttCifh9N5RRH1pE2zsSoHlR7YGyfhWZBSyWrzsc9ylxlKs1xzn9H1tQAdfnoyNA==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
