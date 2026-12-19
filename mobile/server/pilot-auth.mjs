// Loopback-only substitute for Supabase Auth on synthetic data.
import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
export function pilotAuth(password) {
  const sessions = new Set();
  const user = { id: '30000000-0000-4000-8000-000000000001' };
  return createServer(async (req, res) => {
    res.setHeader('Content-Type', 'application/json');
    if (req.url === '/auth/v1/token?grant_type=password') {
      let raw = '';
      for await (const part of req) {
        raw += part;
        if (raw.length > 4096) return res.writeHead(413).end();
      }
      try {
        const input = JSON.parse(raw);
        if (password && input.email === 'admin@demo.example' && input.password === password) {
          const token = randomUUID();
          sessions.add(token);
          return res.end(JSON.stringify({ user, access_token: token, expires_in: 3600 }));
        }
      } catch {}
    }
    const token = req.headers.authorization?.slice(7);
    if (sessions.has(token)) {
      if (req.url === '/auth/v1/user') return res.end(JSON.stringify(user));
      if (req.url === '/auth/v1/logout?scope=local') {
        sessions.delete(token);
        return res.writeHead(204).end();
      }
    }
    res.writeHead(401).end();
  });
}
if (import.meta.main) pilotAuth(process.env.PILOT_PASSWORD).listen(39990, '127.0.0.1');
