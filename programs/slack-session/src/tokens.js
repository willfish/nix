(() => {
  // Brave can be signed in to several workspaces, so the page and local
  // storage hold one xoxc token per team. Put the token for the team in the
  // tab's URL first; the caller uses the first token.
  const team = location.pathname.split('/')[2] || '';
  const preferred = [];
  try {
    const teams = JSON.parse(localStorage.getItem('localConfig_v2') || '{}').teams || {};
    if (team && teams[team] && teams[team].token) preferred.push(teams[team].token);
  } catch (_) {}
  const html = document.documentElement.innerHTML;
  const matches = html.match(/xoxc-[A-Za-z0-9-]+/g) || [];
  const tokens = [];
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const value = localStorage.getItem(localStorage.key(i)) || '';
      tokens.push(...(value.match(/xoxc-[A-Za-z0-9-]+/g) || []));
    }
  } catch (_) {}
  return JSON.stringify({url: location.href, tokens: [...new Set([...preferred, ...matches, ...tokens])]});
})()
