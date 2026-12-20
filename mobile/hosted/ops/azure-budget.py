"""Set a resource-group-filtered monthly cost alert. Does not authorize spending."""
import datetime, json, subprocess, sys

def azure(*args):
    return subprocess.check_output(['az',*args,'-o','tsv'],text=True).strip()

scope='/subscriptions/'+azure('account','show','--query','id')
group=azure('monitor','action-group','show','-g','rg-gaon-prod-worker','-n','gaon-worker-oncall','--query','id')
if not group.lower().startswith(scope.lower()+'/'):
    sys.exit('Wrong action group')
start=datetime.datetime.now(datetime.timezone.utc).date().replace(day=1)
body=dict(properties=dict(category='Cost',amount=500,timeGrain='Monthly',
    timePeriod=dict(startDate=start.isoformat()+'T00:00:00Z'),
    filter=dict(dimensions=dict(name='ResourceGroupName',operator='In',
        values=['rg-gaon-backup','rg-gaon-prod-worker','rg-gaon-staging-worker'])),
    notifications={'actual'+str(n):dict(enabled=True,operator='GreaterThanOrEqualTo',
        threshold=n,thresholdType='Actual',contactEmails=[],contactRoles=['Owner'],contactGroups=[group])
        for n in (50,75,90)}))
url='https://management.azure.com'+scope+'/providers/Microsoft.Consumption/budgets/gaon-monthly?api-version=2024-08-01'
if sys.argv[1:]==['--apply']:
    azure('rest','--method','put','--url',url,'--body',json.dumps(body),'--query','name')
print(azure('rest','--url',url,'--query','properties.notifications.*.threshold'))
