#!/bin/bash
# Optional operator desktop notification. No keys are exported.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
name=in.aapnogaon.usage
root="$HOME/Library/Application Support/$name"
plist="$HOME/Library/LaunchAgents/$name.plist"
mkdir -p "$root" "$HOME/Library/LaunchAgents"
cli=$(command -v "${1:-vercel}")
link=${2:?absolute path to linked production API}
project="$(cd ../../.. && pwd)/package.json"
cp database-usage.mjs usage-watch.mjs "$root/"
node "$root/usage-watch.mjs" "$cli" "$root/state.json" "$link" "$project"
python3 - "$plist" "$name" "$(command -v node)" "$root" "$cli" "$link" "$project" <<'PY'
import os,plistlib,sys
_,path,name,node,root,cli,link,project=sys.argv
with open(path,'wb') as f:
    plistlib.dump(dict(Label=name,EnvironmentVariables={"PATH":os.path.dirname(node)+":/usr/bin:/bin"},WorkingDirectory=root,ProgramArguments=[node,root+'/usage-watch.mjs',cli,root+'/state.json',link,project],StartInterval=21600,RunAtLoad=True),f)
PY
launchctl bootout "gui/$UID/$name" 2>/dev/null || true
launchctl bootstrap "gui/$UID" "$plist"
