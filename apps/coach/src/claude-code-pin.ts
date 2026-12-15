/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.347",
  integrity: {
    "darwin-arm64": "sha512-2JT7VIgQoncL5WzW41NUqmuMfgMJfXIW36ppspvMm3s/PhyXhxYdO6YIdT9yC81lKDbVEKmH/wmJdwJquP1Opg==",
    "darwin-x64": "sha512-Ae7iKYJYYz5jUcNoOqBfLyW/Ip32oe+PYbLsGajBYCUNR/PSmDLZCGsHEM/ZPzpnQGr+nlxrYQoMn0CKcI2w2A==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
