import {execFileSync} from 'node:child_process';
import {readFileSync,renameSync,writeFileSync} from 'node:fs';

export function databaseMeters(data){
  return [
    {metric:'postgres_bytes',limit:500000000,used:data?.bytes},
    {metric:'compute_floor',limit:100,used:Number.isFinite(data?.seconds)?data.seconds/3600*0.25:null},
  ];
}
const meters={
  postgres_bytes:'Database size',compute_floor:'Estimated minimum CU hours',
  fast_data_transfer:'Transfer',fluid_cpu_duration:'CPU',edge_requests:'CDN requests',
  function_invocations:'Functions',fast_origin_transfer:'Origin transfer',fluid_duration:'Memory'
};
export function evaluate(rows,previous={}){
  const levels={},alerts=[];
  for(const [metric,name] of Object.entries(meters)){
    const values=Array.isArray(rows)?rows.filter(r=>r?.metric===metric):[];
    const {limit,used}=values[0]??{};
    const valid=values.length===1 && Number.isFinite(limit) && limit>0 && Number.isFinite(used) && used>=0;
    const level=valid?[90,75,50].find(t=>100*used>=limit*t)??0:-1;
    levels[metric]=level;
    if(level===-1 && previous[metric]!==-1)alerts.push(name+' unavailable');
    if(level>0 && level>(previous[metric]??0))alerts.push(name+' reached '+level+'%');
  }
  return {levels,alerts};
}
if(import.meta.main){
  const [cli,state,link,project]=process.argv.slice(2);
  let previous={};
  try{previous=JSON.parse(readFileSync(state,'utf8'))}catch(e){if(e.code!=='ENOENT')throw e}
  let rows;
  try{
    rows=JSON.parse(execFileSync(cli,['billing','usage','--scope','labish','--json'],
      {timeout:60000,stdio:['ignore','pipe','ignore']})).allowances;
  }catch{rows=[]}
  let data;
  try{
    const script=new URL('./database-usage.mjs',import.meta.url);
    data=JSON.parse(execFileSync(cli,['env','run','--environment','production','--scope','labish','--',process.execPath,
      decodeURIComponent(script.pathname),project],{cwd:link,timeout:30000,stdio:['ignore','pipe','ignore']}));
  }catch{data=null}
  const {levels,alerts}=evaluate([...(Array.isArray(rows)?rows:[]),...databaseMeters(data)],previous);
  if(alerts.length){
    const message=Object.values(levels).every(v=>v===-1)?'Vercel usage unavailable. Check CLI sign-in.':alerts.join(', ');
    // All message components are fixed labels and thresholds, never raw provider output.
    execFileSync('/usr/bin/osascript',['-e','display notification "'+message+'" with title "Aapna Gaon usage"']);
  }
  writeFileSync(state+'.new',JSON.stringify(levels),{mode:0o600});
  renameSync(state+'.new',state);
  if(Object.values(levels).includes(-1))process.exitCode=2;
}
