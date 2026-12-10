/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.341",
  integrity: {
    "darwin-arm64": "sha512-xzdnjz29WjJ1CU2i7RC+CPD1bc2nATAm1nh1hSt+nRJCAFVlf/L9dmdqecDcuAvne0K2jEi1fCoD1adKdPZbfA==",
    "darwin-x64": "sha512-uaMBwPYFIiRCYeiIaolBzhT5SasTlkyY8Hq+zGpSBAA/ldwWmHzfgGjmDpQB+Kd8Syk5aRD6BEcL+syYb6YD5A==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
