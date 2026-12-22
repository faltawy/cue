/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.355",
  integrity: {
    "darwin-arm64": "sha512-QSh2J//lY2glxWW7OZrlDVuOgD1uoZkofdz8qsmFEMGHgyuJzR/ulPp9qngD43EotkRbdiPqywRLHqZmBvtGjA==",
    "darwin-x64": "sha512-rqrXcJsK7VEICMDGyyafbJzHvpYgY/NQn6y1ZwOBLZiVZdZUyPHOMPCS/nTQCNrnLRvhukvHzfN5Fs09exhRrQ==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
