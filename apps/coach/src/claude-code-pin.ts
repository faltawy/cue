/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.358",
  integrity: {
    "darwin-arm64": "sha512-JotRkabD+AyB/ZzADR04TVPAj03CNllYsBbtYiGaPXOHEsY2w/3PVGeeuIaTu14/FPSUwk/ZnqMleAxKaotJ7Q==",
    "darwin-x64": "sha512-JL6Bu3evsZkuwRsW8B7wLTwZ9Qr2jFcdIqNeT1SDavEIc2Da03N8h9FXgo9Z4igahTg5P90REJ1jjCYbCE5Hew==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
