/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.334",
  integrity: {
    "darwin-arm64": "sha512-ElK/2wJj5ZjdzxR4k441lbv54V1lbryJIYwPlo9iBocqRwMbMeG8QWtqSm6E7drN/KuB2dL6aVICQEg+atgawQ==",
    "darwin-x64": "sha512-QaDqz7OS1OhErCSDL+SRFICy9sEBynuA8+ydLG9Xvt+NdcjevmaK7S1DdA5gHViCR4vddkEcg+0+rZqXBU8JUg==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
