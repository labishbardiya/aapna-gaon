#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "${1:?Pass an empty staging directory}"
[[ -z "$(ls -A)" ]] || { echo 'Use an empty staging directory' >&2; exit 1; }
node -e 'const fs=require("fs"),crypto=require("crypto");const key=crypto.createPublicKey(fs.readFileSync(process.argv[1]));fs.writeFileSync("public-key.json",JSON.stringify(key.export({format:"jwk"})))' "${2:?Pass absolute path to viewer PEM}"
if [[ -n "${3:-}" ]]; then
  node "$root/mobile/hosted/owner.mjs" --stage "$3"
fi
mkdir -p mobile/server mobile/hosted/backend public
cp "$root/mobile/hosted/backend/isolation.mjs" mobile/hosted/backend/
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190003_public_description.sql" >descriptions.sql
cp -R "$root/mobile/hosted/backend/." .
echo "Aapna Gaon mobile pilot" > public/index.html
node -e 'const {pg,sharp,zod}=require(process.argv[1]).dependencies;require("fs").writeFileSync("package.json",JSON.stringify({private:true,type:"module",dependencies:{pg,sharp,zod,"@vercel/functions":"4.0.3","@aws-sdk/client-s3":require(process.argv[1]).dependencies["@aws-sdk/client-s3"],"@supabase/storage-js":require(process.argv[1]).dependencies["@supabase/storage-js"]}}))' "$root/package.json"
for f in main issues auth match electoral community images offers outbox public-limits report-categories; do sed -e 's/mysociety\./gaon_trial_01./g' -e 's/max: 6,/max: 2,/' "$root/mobile/server/$f.mjs" >mobile/server/$f.mjs; done
for migration in "$root"/supabase/migrations/*.sql; do
  cat "$migration"
  echo
  if [[ "$migration" == */202612170003_mobile.sql ]]; then break; fi
done | sed -E '/^(begin|commit);/d;s/mysociety/gaon_trial_01/g' >trial.sql
echo "insert into gaon_trial_01.wards(name) values ('Dhindha'),('Bhagwatpura'),('Chandsinghpura'),('Kanderiyan Ki Dhani');" >>trial.sql
sed -E '/^(begin|commit);/d;s/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612170004_public_register.sql" >register.sql
sed -E '/^(begin|commit);/d;s/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612170005_community_board.sql" >community.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190001_blood_receipts.sql" >receipts.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190002_alert_outbox.sql" >outbox.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190004_blood_offers.sql" >offers.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190005_admin_audit.sql" >audit.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612190006_private_images.sql" >images.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200007_archived_images.sql" >>images.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200001_electoral.sql" >electoral.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200002_voter_names.sql" >>electoral.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200003_slip_fields.sql" >>electoral.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200004_private_access.sql" >private-access.sql
cat "$root/mobile/hosted/ops/backup-access.sql" >>private-access.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612200005_slip_transcript.sql" >>electoral.sql
sed 's/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612210001_home_revision.sql" >home.sql
sed -E '/^(begin|commit);/d;s/mysociety/gaon_trial_01/g' "$root/supabase/migrations/202612260001_completed_work.sql" >work.sql
