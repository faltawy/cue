/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.351",
  integrity: {
    "darwin-arm64": "sha512-jmyVpa+v5MkyQmItw2Pl8MTv/Y/E0aGlUxKQEVWc2gW5x4+WiR4FMQSNyRUFxnEl5n+uC1KT+xGM8e4j/mP/sw==",
    "darwin-x64": "sha512-MAorlD7JwTYmczW8WLanHVto30WyV6tYH++njdBBtakdp9OzC+nSZN/1Fg0T7HZvLUflkvHNCQHNjxDFMf0ipQ==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
