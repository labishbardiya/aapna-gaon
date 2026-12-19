// Only the protected API supplies these destinations after a successful mutation.
const labels = new Map([
  ['offerBlood','रक्तदाता तैयार है · A volunteer is ready'],
  ['shareOffer','संपर्क उपलब्ध है · Contact available'],
  ['approve', 'शिकायत मंज़ूर हुई · Approved'],
  ['reject', 'शिकायत अस्वीकृत · Declined'],
  ['refer', 'विभाग को भेजा · Referred'],
  ['start', 'काम शुरू हुआ · Work started'],
  ['update', 'नई जानकारी · Progress update'],
  ['resolve', 'समस्या हल हुई · Resolved'],
  ['confirm', 'समाधान की पुष्टि हुई · Resolution confirmed'],
  ['reopen', 'फिर से खोला गया · Reopened'],
  ['merge', 'शिकायतें जोड़ी गईं · Issues merged'],
]);

export function issueAlerts(event) {
  const blood = ['offerBlood','shareOffer'].includes(event?.action);
  if (!labels.has(event?.action) || !(blood ? event.ref==='blood' : /^AG-[0-9]+$/.test(event.ref)) ||
      !Array.isArray(event.topics) || !event.topics.every(t => /^gi_[a-f0-9]{64}$/.test(t))) return [];
  const topics = [...new Set(event.topics)];
  const alerts = [];
  // FCM accepts five topics per condition. Each installation now owns one destination.
  for (let i = 0; i < topics.length; i += 5) {
    const group = topics.slice(i, i + 5);
    alerts.push({
      ...(group.length === 1 ? { topic: group[0] } :
        { condition: group.map(t => `'${t}' in topics`).join(' || ') }),
      notification: { title: (blood ? '' : event.ref + ' · ') + labels.get(event.action),
        body: blood ? 'रक्तदाता बोर्ड देखें · Open the blood board' : 'विवरण देखें · Open My issues for details' },
      data: { route: event.ref },
      android: { priority: 'HIGH', ttl: blood ? '900s' : '86400s', notification: {
        channel_id: 'issue_updates', tag: event.ref, sound: 'default' } },
      apns: { headers: { 'apns-priority': '10', 'apns-push-type': 'alert',
        'apns-collapse-id': event.ref, 'apns-expiration': String(Math.floor(Date.now()/1000)+(blood?900:86400)) },
        payload: { aps: { sound: 'default' } } },
    });
  }
  return alerts;
}
