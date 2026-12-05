/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.337",
  integrity: {
    "darwin-arm64": "sha512-elshmmBZ3tSdCzxf44MX9erd3Xb52+ciPdv0YaxHXzOZjKocsvJNOoVn40DVqpI5D2HYmkqtEGmiYiBUg1EBdg==",
    "darwin-x64": "sha512-/7G3trnNXxtNzo32FF4XwYPhonvjf2OZmXj6eCoxT72frsOEYXgYBK6dimH3xVfv4gc2ud+ai/SIqYRmiFJzbg==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
