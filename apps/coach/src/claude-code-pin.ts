/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.352",
  integrity: {
    "darwin-arm64": "sha512-zBR8+aMjWpYq0aJl3xFJ8yiqDPmXfaVRq7lhuUsutaXygEmOa8GqO00J/GHYuxdwNxXEPk5VlyyXUNtymM8xUg==",
    "darwin-x64": "sha512-bXg/K7+UOPI72etXb1tI1JVTsRESxr4Hp2B0cQZKmgI7Kb3Ygb+ybjGP+wV8/iUAyrDn9bolDZOHDGhEWSCEuA==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
