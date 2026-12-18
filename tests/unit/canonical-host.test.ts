import { createRequire } from "module";
import { describe, expect, it } from "vitest";

const require = createRequire(import.meta.url);
const { canonicalRedirectLocation } = require("../../lib/canonical-host.cjs");

describe("canonical host redirect", () => {
  it("sends alias hosts to tripthrd.com and keeps the path", () => {
    expect(
      canonicalRedirectLocation("tripthrd.app", "/share/abc?x=1")
    ).toBe("https://tripthrd.com/share/abc?x=1");
    expect(canonicalRedirectLocation("www.tripthrd.com:443", "/api/health")).toBe(
      "https://tripthrd.com/api/health"
    );
    expect(canonicalRedirectLocation("WWW.TRIPTHRD.APP", "/")).toBe(
      "https://tripthrd.com/"
    );
  });

  it("leaves the canonical host and the Railway host alone", () => {
    expect(canonicalRedirectLocation("tripthrd.com", "/api/health")).toBeNull();
    expect(
      canonicalRedirectLocation(
        "tripthread-backend-production.up.railway.app",
        "/api/health"
      )
    ).toBeNull();
    expect(canonicalRedirectLocation("localhost:3000", "/")).toBeNull();
  });
});
