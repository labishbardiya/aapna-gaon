import { createHmac } from 'node:crypto';
import { isIP, SocketAddress } from 'node:net';

// Only the public Vercel edge supplies this value. Never forward a client bucket.
export function networkTag(address, secret) {
  if (!secret || typeof address !== 'string' || address.includes('%') || !isIP(address))
    return null;
  let scope = address;
  if (isIP(address) === 6) {
    const ip = new SocketAddress({address, family: 'ipv6'}).address;
    if (ip.startsWith('::ffff:') && isIP(ip.slice(7)) === 4) scope = ip.slice(7);
    else {
      const [left, right] = ip.split('::');
      const start = left ? left.split(':') : [];
      const end = right ? right.split(':') : [];
      scope = [...start, ...Array(8 - start.length - end.length).fill('0'), ...end]
        .slice(0, 4).join(':') + '::/64';
    }
  }
  return createHmac('sha256', secret).update('gaon-network-v1:' + scope).digest('hex');
}
