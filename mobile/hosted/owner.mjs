import { randomBytes, createHash } from 'node:crypto';
import { readFileSync, writeFileSync, statSync } from 'node:fs';

const [, , mode, path] = process.argv;
const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
if (mode === '--create') {
  const key = Array.from(randomBytes(26), b => alphabet[b % 32]).join('');
  writeFileSync(path, key, { mode: 0o600, flag: 'wx' });
} else {
  if (statSync(path).mode & 0o077) throw Error('Restrict the owner file to your user');
  const key = readFileSync(path, 'utf8').trim();
  if (!/^[A-HJ-NP-Z2-9]{26}$/.test(key)) throw Error('Invalid owner file');
  if (mode === '--stage') {
    const config = JSON.parse(readFileSync('public-key.json', 'utf8'));
    config.ownerHash = createHash('sha256').update('owner-v1:' + key).digest('hex');
    config.rotateOwner = process.env.ROTATE_OWNER === 'yes';
    writeFileSync('public-key.json', JSON.stringify(config));
  } else if (mode === '--show' && process.stdout.isTTY) {
    console.log('Gaon Preview · Village → Admin sign in');
    console.log('Private owner password · Hyphens optional');
    console.log([key.slice(0,6), ...key.slice(6).match(/.{5}/g)].join("-"));
    console.log('Keep this password private. Press Return to clear this window.');
    process.stdin.once('data', () => { process.stdout.write('\x1b[2J\x1b[3J\x1b[H'); process.exit(); });
  } else throw Error('Use a private terminal');
}
