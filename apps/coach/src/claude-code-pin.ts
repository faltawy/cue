/**
 * Cue's own copy of Claude Code: the SDK's platform package at the SDK
 * version in package.json, verified against npm's SHA-512 integrity for
 * each platform. scripts/claude-code-bump.ts moves all of it together.
 */
export const CLAUDE_CODE_PIN = {
  sdkVersion: "0.3.348",
  integrity: {
    "darwin-arm64": "sha512-gfjtGlYeAXv1lqM7T3cSC0GWC3qVFdOd3nj66zCjRBo2PG40WdPZPS6aV+fJD6JdE+e8zKseI57qfVtotC1XYg==",
    "darwin-x64": "sha512-j+m6tNuhySpu+90anpq6txDGwB/q/FpAuWheEzsoDPEhT35qCpwlop+ba9elhlfhbm5kluhdYqQ4Rvy6rDZs0g==",
  },
} as const satisfies { sdkVersion: string; integrity: Record<string, `sha512-${string}`> };
