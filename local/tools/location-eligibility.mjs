#!/usr/bin/env node
/**
 * location-eligibility.mjs: read a posting's LOCATION label (not its JD) for
 * remote-from-Maryland eligibility. Advisory only: it labels jobs in the app;
 * the evaluation gate (md-eligibility.mjs on the full JD) still decides.
 *
 *   eligible    remote, and Maryland (or the whole US) is named
 *   likely      remote, no state named (nationwide or unspecified)
 *   restricted  remote, but only other states are named: confirm before applying
 *   not-remote  no remote wording / hybrid / onsite
 *   unknown     empty
 */
const STATES = {
  AL: 'Alabama', AK: 'Alaska', AZ: 'Arizona', AR: 'Arkansas', CA: 'California', CO: 'Colorado', CT: 'Connecticut', DE: 'Delaware', DC: 'District of Columbia',
  FL: 'Florida', GA: 'Georgia', HI: 'Hawaii', ID: 'Idaho', IL: 'Illinois', IN: 'Indiana', IA: 'Iowa', KS: 'Kansas', KY: 'Kentucky', LA: 'Louisiana', ME: 'Maine',
  MD: 'Maryland', MA: 'Massachusetts', MI: 'Michigan', MN: 'Minnesota', MS: 'Mississippi', MO: 'Missouri', MT: 'Montana', NE: 'Nebraska', NV: 'Nevada',
  NH: 'New Hampshire', NJ: 'New Jersey', NM: 'New Mexico', NY: 'New York', NC: 'North Carolina', ND: 'North Dakota', OH: 'Ohio', OK: 'Oklahoma', OR: 'Oregon',
  PA: 'Pennsylvania', RI: 'Rhode Island', SC: 'South Carolina', SD: 'South Dakota', TN: 'Tennessee', TX: 'Texas', UT: 'Utah', VT: 'Vermont', VA: 'Virginia',
  WA: 'Washington', WV: 'West Virginia', WI: 'Wisconsin', WY: 'Wyoming',
};
const REMOTE = /\b(remote|work from (home|anywhere)|home[- ]based|telecommute|virtual|distributed|anywhere|nationwide)\b/i;
const NOT_REMOTE = /\b(hybrid|on-?site|in[- ]office)\b/i;
// Workday codes like "USA-NC-Remote" name the req's home office, not a residency rule.
const WORKDAY_CODE = /\bUSA?-[A-Z]{2}-Remote\b/;

export function namedStates(label) {
  const found = new Set();
  for (const [code, name] of Object.entries(STATES)) {
    if (new RegExp(`\\b${name}\\b`, 'i').test(label)) found.add(code);
    // Two-letter codes only in clear positions ("Remote - TX", "Austin, TX", "(CA, NY)").
    if (new RegExp(`(?:^|[,(/|;]\\s*|-\\s+|\\s-\\s*)${code}(?=\\s*(?:$|[,)/|;]|\\s-|\\s+(?:or|and)\\b))`).test(label)) found.add(code);
  }
  // "Washington, DC" / "Washington D.C." is DC, not the state.
  if (/washington,?\s*d\.?c\.?/i.test(label)) found.delete('WA');
  return [...found];
}

export function locationEligibility(label = '') {
  const l = String(label || '').trim();
  if (!l) return { verdict: 'unknown', text: 'Location not stated' };
  if (NOT_REMOTE.test(l)) return { verdict: 'not-remote', text: 'Hybrid or on-site' };
  if (!REMOTE.test(l)) return { verdict: 'not-remote', text: 'No remote wording in location' };
  if (WORKDAY_CODE.test(l)) return { verdict: 'likely', text: 'Remote (US); confirm Maryland in the posting' };
  const states = namedStates(l);
  if (states.length === 0) return { verdict: 'likely', text: 'Remote (US); no state restriction in location' };
  if (states.includes('MD')) return { verdict: 'eligible', text: 'Remote; Maryland named' };
  return { verdict: 'restricted', text: `Remote; location names ${states.join(', ')}: confirm Maryland is eligible` };
}

if (process.argv[1] && import.meta.url.endsWith(process.argv[1].split('/').pop()) && process.argv.includes('--self-test')) {
  const cases = [
    ['Remote - Texas', 'restricted'], ['US Remote', 'likely'], ['Remote (CA, NY, TX only)', 'restricted'], ['USA-NC-Remote', 'likely'],
    ['Remote - Maryland', 'eligible'], ['Remote, MD or VA', 'eligible'], ['Anywhere in the U.S.', 'likely'], ['Baltimore, MD', 'not-remote'],
    ['Hybrid - Austin, TX', 'not-remote'], ['Remote United States', 'likely'], ['Remote, Ohio, United States of America', 'restricted'],
    ['Remote - Washington, DC', 'restricted'], ['', 'unknown'], ['US-Remote, Chicago, Atlanta', 'likely'], ['Home Based - Americas', 'likely'],
  ];
  let fails = 0;
  for (const [l, want] of cases) { const got = locationEligibility(l).verdict; if (got !== want) { fails++; console.log(`FAIL ${JSON.stringify(l)}: ${got} != ${want}`); } }
  console.log(`location-eligibility: ${fails ? `${fails} failed` : `all ${cases.length} passed`}`);
  process.exit(fails ? 1 : 0);
}
