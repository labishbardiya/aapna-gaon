const {app}=require('@azure/functions');
const {tick}=require('./tick.js');

app.timer('gaonRecovery',{
  schedule:'0 * * * * *',
  useMonitor:true,
  runOnStartup:false,
  handler:async (timer,context)=>{
    if (timer.isPastDue) context.warn('Gaon recovery tick delayed');
    await tick(process.env,fetch,message=>context.log(message));
  },
});
