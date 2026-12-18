"use strict";

const CANONICAL_HOST = "tripthrd.com";
const ALIAS_HOSTS = new Set([
  "www.tripthrd.com",
  "tripthrd.app",
  "www.tripthrd.app",
]);

function hostnameFromHeader(hostHeader) {
  if (!hostHeader || typeof hostHeader !== "string") return "";
  return hostHeader.split(":")[0].trim().toLowerCase();
}

function canonicalRedirectLocation(hostHeader, requestUrl) {
  const host = hostnameFromHeader(hostHeader);
  if (!ALIAS_HOSTS.has(host)) return null;
  const path = requestUrl && requestUrl.startsWith("/") ? requestUrl : "/";
  return `https://${CANONICAL_HOST}${path}`;
}

module.exports = {
  CANONICAL_HOST,
  canonicalRedirectLocation,
};
