import { describe, expect, it } from "vitest";
import { privacySections, termsSections, LEGAL_UPDATED } from "@/lib/legal";

describe("legal copy", () => {
  it("keeps a dated privacy note and terms with the usual sections", () => {
    expect(LEGAL_UPDATED).toBe("21 December 2026");
    const privacy = privacySections
      .flatMap((section) => [section.title, ...section.paragraphs])
      .join("\n");
    const terms = termsSections
      .flatMap((section) => [section.title, ...section.paragraphs])
      .join("\n");

    expect(privacy).toContain("Cloudinary");
    expect(privacy).toContain("does not sell");
    expect(privacy).toContain("under 13");
    expect(terms).toContain("at least 13");
    expect(terms).toContain("laws of India");
    expect(terms).toContain("Trip money");
  });
});
