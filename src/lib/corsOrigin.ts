const localOrigins = [
  "http://localhost:3000",
  "http://localhost:3001",
  "http://127.0.0.1:3000",
  "http://127.0.0.1:3001",
];

/** Origins allowed to call the API from a browser. Read on each request. */
export function allowedBrowserOrigins(
  raw = process.env.ALLOWED_ORIGINS || process.env.ALLOWED_ORIGIN
): string[] {
  if (!raw?.trim()) return localOrigins;
  return raw
    .split(",")
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0);
}

/** The origin to echo, or null when the browser must be refused. */
export function accessControlAllowOrigin(
  requestOrigin: string | null,
  allowed = allowedBrowserOrigins()
): string | null {
  if (!requestOrigin) return null;
  return allowed.includes(requestOrigin) ? requestOrigin : null;
}
