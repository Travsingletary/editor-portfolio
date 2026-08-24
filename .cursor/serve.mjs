#!/usr/bin/env node
// Minimal zero-dependency static file server with HTTP Range support.
// Used by the Cloud Agent dev environment to serve the static portfolio
// (index.html + assets) the same way Vercel serves the repo root.
import http from 'node:http';
import { createReadStream, promises as fs } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const PORT = Number(process.env.PORT || 8083);
const HOST = process.env.HOST || '0.0.0.0';
// Serve the repository root (parent of this .cursor directory).
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.mp4': 'video/mp4',
  '.webm': 'video/webm',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
};

function contentType(p) {
  return MIME[path.extname(p).toLowerCase()] || 'application/octet-stream';
}

async function resolveFile(urlPath) {
  const decoded = decodeURIComponent(urlPath.split('?')[0]);
  // Prevent path traversal.
  const safe = path.normalize(decoded).replace(/^(\.\.[/\\])+/, '');
  let filePath = path.join(ROOT, safe);
  if (!filePath.startsWith(ROOT)) return null;
  let stat;
  try {
    stat = await fs.stat(filePath);
  } catch {
    return null;
  }
  if (stat.isDirectory()) {
    filePath = path.join(filePath, 'index.html');
    try {
      stat = await fs.stat(filePath);
    } catch {
      return null;
    }
  }
  return { filePath, size: stat.size };
}

const server = http.createServer(async (req, res) => {
  const resolved = await resolveFile(req.url || '/');
  if (!resolved) {
    res.writeHead(404, { 'Content-Type': 'text/plain' });
    res.end('404 Not Found');
    console.log(`${res.statusCode} ${req.method} ${req.url}`);
    return;
  }
  const { filePath, size } = resolved;
  const type = contentType(filePath);
  const range = req.headers.range;

  if (range) {
    const match = /bytes=(\d*)-(\d*)/.exec(range);
    if (match) {
      let start = match[1] === '' ? 0 : parseInt(match[1], 10);
      let end = match[2] === '' ? size - 1 : parseInt(match[2], 10);
      if (Number.isNaN(start) || Number.isNaN(end) || start > end || end >= size) {
        res.writeHead(416, { 'Content-Range': `bytes */${size}` });
        res.end();
        console.log(`416 ${req.method} ${req.url}`);
        return;
      }
      res.writeHead(206, {
        'Content-Type': type,
        'Content-Range': `bytes ${start}-${end}/${size}`,
        'Accept-Ranges': 'bytes',
        'Content-Length': end - start + 1,
        'Cache-Control': 'no-cache',
      });
      if (req.method === 'HEAD') return res.end();
      createReadStream(filePath, { start, end }).pipe(res);
      console.log(`206 ${req.method} ${req.url} bytes=${start}-${end}`);
      return;
    }
  }

  res.writeHead(200, {
    'Content-Type': type,
    'Content-Length': size,
    'Accept-Ranges': 'bytes',
    'Cache-Control': 'no-cache',
  });
  if (req.method === 'HEAD') return res.end();
  createReadStream(filePath).pipe(res);
  console.log(`200 ${req.method} ${req.url}`);
});

server.listen(PORT, HOST, () => {
  console.log(`Static portfolio server running at http://${HOST}:${PORT} (root: ${ROOT})`);
});
