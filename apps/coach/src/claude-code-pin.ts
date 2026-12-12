/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.346",
  integrity: {
    "darwin-arm64": "sha512-dgpZvJPNB1QwztBSXsibH6nCFCc/XqT5+VI+GFxXle87+dU3HsWCSfA4aRPDkZnNxNBP1JQgnYJPfcNAjhmxLA==",
    "darwin-x64": "sha512-0lTc7hpaeb0kZxQJb/TkLx3FBwwwPYZsPsKpGbDgGtZDB2nAt2Eae/+EFnv8E8GD48sCpermub6QVqlB1qisvA==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
