import { describe, expect, it } from "vitest";
import { validateFileUpload } from "../../src/lib/security";
import {
  canonicalMediaMime,
  detectMediaMimeType,
  mediaMimesMatch,
} from "../../src/lib/mediaMime";

describe("media upload validation", () => {
  it("allows iOS HEIC photos and QuickTime videos", () => {
    expect(
      validateFileUpload({
        name: "IMG_1234.HEIC",
        type: "image/heic",
        size: 2048,
      }).isValid
    ).toBe(true);

    expect(
      validateFileUpload({
        name: "clip.mov",
        type: "video/quicktime",
        size: 4096,
      }).isValid
    ).toBe(true);
  });

  it("treats Cloudinary and iOS MIME aliases as the same type", () => {
    expect(canonicalMediaMime("image/jpg")).toBe("image/jpeg");
    expect(canonicalMediaMime("video/mov")).toBe("video/quicktime");
    expect(mediaMimesMatch("video/quicktime", "video/mov")).toBe(true);
    expect(mediaMimesMatch("image/heif", "image/heic")).toBe(true);
  });

  it("detects HEIC and QuickTime file headers", () => {
    const heic = Buffer.concat([
      Buffer.from([0x00, 0x00, 0x00, 0x18]),
      Buffer.from("ftypheic"),
    ]);
    const mov = Buffer.concat([
      Buffer.from([0x00, 0x00, 0x00, 0x14]),
      Buffer.from("ftypqt  "),
    ]);
    expect(detectMediaMimeType(heic)).toBe("image/heic");
    expect(detectMediaMimeType(mov)).toBe("video/quicktime");
  });
});
