/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.335",
  integrity: {
    "darwin-arm64": "sha512-pQZfxJhTjCH9u/pF4nAM2uxFUA2rmcUnZUR0hw3OlAg0EKxowRV4/RnnF4DnK9Ogw5DdAtPlcbQcpC43pDv/aQ==",
    "darwin-x64": "sha512-hT9iL4rbdmd0hMYCHWrnxQazjiutNOaaQKDx7OYw9gCKjStrCQj9Zz3WYxjO8KD0FzR86eZpRxzDYYMiJDp9zA==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
