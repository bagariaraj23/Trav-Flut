const HEIC_BRANDS = new Set([
  "heic",
  "heix",
  "heif",
  "hevc",
  "hevx",
  "heim",
  "heis",
  "hevm",
  "hevs",
  "mif1",
  "msf1",
]);

export function canonicalMediaMime(mime: string): string {
  const normalized = mime.toLowerCase();
  if (normalized === "image/jpg") return "image/jpeg";
  if (normalized === "image/heif") return "image/heic";
  if (normalized === "video/mov") return "video/quicktime";
  if (normalized === "video/m4v" || normalized === "video/x-m4v") {
    return "video/mp4";
  }
  if (normalized === "video/avi") return "video/x-msvideo";
  return normalized;
}

export function mediaMimesMatch(expected: string, detected: string): boolean {
  return canonicalMediaMime(expected) === canonicalMediaMime(detected);
}

export function detectMediaMimeType(buffer: Buffer): string | null {
  if (buffer.length >= 3) {
    if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
      return "image/jpeg";
    }
  }

  if (buffer.length >= 8) {
    const pngHeader = Buffer.from([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
    ]);
    if (buffer.subarray(0, 8).equals(pngHeader)) {
      return "image/png";
    }
  }

  if (buffer.length >= 6) {
    const signature = buffer.subarray(0, 6).toString("ascii");
    if (signature == "GIF87a" || signature == "GIF89a") {
      return "image/gif";
    }
  }

  if (buffer.length >= 12) {
    const brand = buffer.subarray(4, 8).toString("ascii");
    if (brand === "ftyp") {
      const majorBrand = buffer.subarray(8, 12).toString("ascii");
      const major = majorBrand.trim().toLowerCase();
      if (HEIC_BRANDS.has(major)) {
        return "image/heic";
      }
      if (majorBrand === "qt  " || major === "qt") {
        return "video/quicktime";
      }
      return "video/mp4";
    }
  }

  if (buffer.length >= 12) {
    const riff = buffer.subarray(0, 4).toString("ascii");
    const avi = buffer.subarray(8, 12).toString("ascii");
    if (riff === "RIFF" && avi === "AVI ") {
      return "video/x-msvideo";
    }
  }

  return null;
}
