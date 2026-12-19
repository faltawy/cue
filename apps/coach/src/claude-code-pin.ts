/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.353",
  integrity: {
    "darwin-arm64": "sha512-PrZoJvdaWRwgDa/9bxAuXzeuYWcK4p833K5q9q9ESGD6MXEgEnwzNzgLdzQS6nZE+t67Dh8i6Gi2GZDd9+DlCg==",
    "darwin-x64": "sha512-HAikHkZy0gjDn+70ivuB1PipiUOvdbIG3nRZ5yn69fcinG2b+++UOFs6DE9BcLfSLRHRUILP1kFgVwiiVMDx5w==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
