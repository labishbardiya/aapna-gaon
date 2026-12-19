// Separate budgets keep complaint traffic from exhausting the emergency allowance.
const budgets = Object.freeze({ file: 60, support: 240, need: 12, board: 60 });

export async function publicLimit(db, limit, action, network, installation) {
  if (!Object.hasOwn(budgets, action)) throw Error('Unknown submission category');
  try {
    if (action === 'need') await limit(db, 'urgent:' + installation, 3, 300);
    if (network) await limit(db, 'network:' + action + ':' + network, budgets[action], 60);
  } catch (error) {
    if (error.httpStatus === 429) console.warn('Submission throttled', action);
    throw error;
  }
}
