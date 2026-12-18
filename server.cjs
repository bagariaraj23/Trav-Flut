"use strict";

// chat-ws validates DATABASE_URL, JWT_SECRET, and MAPBOX_ACCESS_TOKEN at import time,
// before Next loads next.config.js (which is what calls dotenv). Load .env first.
require("dotenv").config();

// Shared chat event bus - must load before Next/chat-ws so API and WS use same instance
require("./lib/chat-events-bus.cjs");

// Next.js expects globalThis.AsyncLocalStorage (set by its CLI). Set it for custom server.
const { AsyncLocalStorage } = require("async_hooks");
globalThis.AsyncLocalStorage = AsyncLocalStorage;

const { createServer } = require("http");
const { parse } = require("url");
const next = require("next");
const { WebSocketServer } = require("ws");
const { attachChatWebSocket } = require("./dist/chat-ws.cjs");
const { canonicalRedirectLocation } = require("./lib/canonical-host.cjs");

const port = parseInt(process.env.PORT || "3000", 10);
const dev = process.env.NODE_ENV !== "production";
const app = next({ dev });
const handle = app.getRequestHandler();

function allowedBrowserOrigin(origin) {
  if (!origin) return null;
  const raw = process.env.ALLOWED_ORIGINS || process.env.ALLOWED_ORIGIN || "";
  const allowed = raw
    .split(",")
    .map((value) => value.trim())
    .filter((value) => value.length > 0);
  return allowed.includes(origin) ? origin : null;
}

function applyApiCors(req, res) {
  const pathname = parse(req.url || "", true).pathname || "";
  if (!pathname.startsWith("/api")) return null;
  const origin = allowedBrowserOrigin(req.headers.origin);
  if (!origin) return pathname;
  const writeHead = res.writeHead;
  res.writeHead = function patchedWriteHead(status, reason, headers) {
    if (typeof reason === "string") {
      headers = Object.assign({}, headers, {
        "Access-Control-Allow-Origin": origin,
        Vary: "Origin",
      });
    } else if (reason && typeof reason === "object") {
      reason = Object.assign({}, reason, {
        "Access-Control-Allow-Origin": origin,
        Vary: "Origin",
      });
    }
    res.setHeader("Access-Control-Allow-Origin", origin);
    res.setHeader("Vary", "Origin");
    res.setHeader("Access-Control-Allow-Credentials", "true");
    res.setHeader(
      "Access-Control-Allow-Methods",
      "GET, POST, PUT, DELETE, PATCH, OPTIONS"
    );
    res.setHeader(
      "Access-Control-Allow-Headers",
      "Content-Type, Authorization, X-Requested-With"
    );
    return writeHead.call(this, status, reason, headers);
  };
  return pathname;
}

app.prepare().then(() => {
  const server = createServer((req, res) => {
    const redirectTo = canonicalRedirectLocation(req.headers.host, req.url);
    if (redirectTo) {
      res.writeHead(308, { Location: redirectTo });
      res.end();
      return;
    }
    const apiPath = applyApiCors(req, res);
    if (apiPath && req.method === "OPTIONS") {
      res.writeHead(204);
      res.end();
      return;
    }
    const parsedUrl = parse(req.url, true);
    handle(req, res, parsedUrl);
  });

  const wss = new WebSocketServer({ noServer: true });
  attachChatWebSocket(wss);

  server.on("upgrade", (req, socket, head) => {
    const { pathname } = parse(req.url || "", true);
    if (pathname === "/chat") {
      wss.handleUpgrade(req, socket, head, (ws) => {
        wss.emit("connection", ws, req);
      });
    } else {
      socket.destroy();
    }
  });

  const host = process.env.HOST || "0.0.0.0";
  server.listen(port, host, () => {
    console.log(
      `> Server listening at http://${host}:${port} (${dev ? "development" : "production"})`
    );
    console.log("> WebSocket chat endpoint: ws://" + (host === "0.0.0.0" ? "localhost" : host) + ":" + port + "/chat");
  });
});
