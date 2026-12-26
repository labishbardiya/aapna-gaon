import {writeFileSync, rmSync} from 'node:fs';

export function clientSettings(raw) {
  const input = JSON.parse(raw);
  const output = {};
  for (const platform of ['preview', 'android', 'ios']) {
    const {appId, apiKey} = input[platform] ?? {};
    const os = platform === 'ios' ? 'ios' : 'android';
    if (typeof appId !== 'string' || !appId.startsWith('1:601102324416:' + os + ':') ||
        typeof apiKey !== 'string' || !/^AIza[\w-]{35}$/.test(apiKey)) {
      throw new Error('Invalid Firebase client settings for ' + platform);
    }
    output[platform] = {appId, apiKey};
  }
  return output;
}

if (import.meta.main) {
  const file = new URL('./public/push.json', import.meta.url);
  const env = process.env;
  if (env.VERCEL && (!env.VERCEL_PROJECT_ID || !env.VERCEL_ENV)) throw new Error("Enable Vercel system environment variables");
  rmSync(file, {force: true});
  if (env.VERCEL_ENV === 'production' && env.VERCEL_PROJECT_ID === 'prj_JUwOc9QH8FxfdySV6zO6K4wWvQFb') {
    if (!env.GAON_PUBLIC_PUSH_JSON) throw new Error('Missing public push settings');
    writeFileSync(file, JSON.stringify(clientSettings(env.GAON_PUBLIC_PUSH_JSON)));
  }
}
