import { afterEach, describe, expect, it } from "vitest";
import { accessControlAllowOrigin, allowedBrowserOrigins } from "@/lib/corsOrigin";

const original = process.env.ALLOWED_ORIGINS;

afterEach(() => {
  if (original === undefined) delete process.env.ALLOWED_ORIGINS;
  else process.env.ALLOWED_ORIGINS = original;
});

describe("browser CORS origin", () => {
  it("echoes an allowed origin and refuses the others", () => {
    const allowed = allowedBrowserOrigins(
      "https://app.tripthrd.com, https://tripthrd.com"
    );
    expect(accessControlAllowOrigin("https://app.tripthrd.com", allowed)).toBe(
      "https://app.tripthrd.com"
    );
    expect(accessControlAllowOrigin("https://tripthrd.com", allowed)).toBe(
      "https://tripthrd.com"
    );
    expect(accessControlAllowOrigin("http://localhost:3000", allowed)).toBeNull();
    expect(accessControlAllowOrigin(null, allowed)).toBeNull();
  });
});
