import { afterEach, describe, expect, it } from "vitest";
import { appAuthHref } from "@/app/landing/appWebUrl";

const original = process.env.NEXT_PUBLIC_APP_WEB_URL;

afterEach(() => {
  if (original === undefined) delete process.env.NEXT_PUBLIC_APP_WEB_URL;
  else process.env.NEXT_PUBLIC_APP_WEB_URL = original;
});

describe("appAuthHref", () => {
  it("builds login and signup links from the web origin", () => {
    process.env.NEXT_PUBLIC_APP_WEB_URL = "https://trav-flut-production.up.railway.app/";
    expect(appAuthHref("login")).toBe("https://trav-flut-production.up.railway.app/login");
    expect(appAuthHref("signup")).toBe("https://trav-flut-production.up.railway.app/signup");
  });

  it("returns null when the web origin is missing", () => {
    delete process.env.NEXT_PUBLIC_APP_WEB_URL;
    expect(appAuthHref("login")).toBeNull();
  });
});
