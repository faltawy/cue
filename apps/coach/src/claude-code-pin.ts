/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.336",
  integrity: {
    "darwin-arm64": "sha512-Bfdv7nGCYBP2lLwvjqOCl2e74cW+6zbeA+OdRvQBt0ToLHc6NPEoRpx40jRWYguarqWfouPdPvH9SBcv0eYo6w==",
    "darwin-x64": "sha512-oZ7EKx0hflSxLgr8TgJbI3j1bRn5NfAlfflSp7pxewj+QM9DKYmf6WIQnlfGu/JeVqwnYLfw89ICBaFbIrj+Fg==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
