import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.7.0/firebase-app.js';
import { getAuth, setPersistence, inMemoryPersistence, onAuthStateChanged, signInWithPopup, GoogleAuthProvider, OAuthProvider, signOut as firebaseSignOut } from 'https://www.gstatic.com/firebasejs/12.7.0/firebase-auth.js';
import { mayOpenWorkspace } from './admin-access.js';
'use strict';
// Retired project: configure your own Firebase project before enabling sign-in.
const FIREBASE_CONFIG = {
 apiKey: 'YOUR_FIREBASE_API_KEY',
 authDomain: 'YOUR_FIREBASE_PROJECT.firebaseapp.com',
 projectId: 'YOUR_FIREBASE_PROJECT'
};
if (FIREBASE_CONFIG.apiKey === 'YOUR_FIREBASE_API_KEY') {
 document.querySelectorAll('.provider').forEach(button => { button.disabled = true; });
 document.querySelector('#auth-loading').hidden = true;
 const message = document.querySelector('#login-error');
 message.textContent = 'SkyLink is retired. Sign-in is disabled in this source preview. Configure your own Firebase project to enable it.';
 message.hidden = false;
} else {
 const auth = getAuth(initializeApp(FIREBASE_CONFIG));
let currentAccount;
let authBusy = false;
let authRevision = 0;
const pending = document.querySelector('#access-pending');

const login = document.querySelector('#login');
const dashboard = document.querySelector('#dashboard');
const errorBox = document.querySelector('#login-error');

let toastTimer;
const headings = { overview: ['Your operations, at a glance.', 'A home for your network, your team, and what comes next.'], nodes: ['Your network. One view.', 'The future home for node locations, availability, and self-reported statistics.'], diagnostics: ['Know what’s reachable.', 'A starting point for availability checks and network diagnostics.'], team: ['The people behind the network.', 'A foundation for onboarding developers and managing workspace access.'], notes: ['Keep the context close.', 'A future home for runbooks, deployment notes, and operational decisions.'] };
const head = (view) => `<div class="page-head"><div><div class="eyebrow">SKYLINK / ${view.toUpperCase()}</div><h1>${headings[view][0]}</h1><p>${headings[view][1]}</p></div><span class="badge">SETUP IN PROGRESS</span></div>`;
const empty = (icon, title, text, button, action) => `<div class="empty-state"><div class="empty-icon" aria-hidden="true">${icon}</div><h3>${title}</h3><p>${text}</p>${button ? `<button class="secondary" data-action="${action}">${button} →</button>` : ''}</div>`;
const panel = (title, tag, body) => `<section class="panel"><div class="panel-head"><h2>${title}</h2><small>${tag}</small></div>${body}</section>`;
function render(view = 'overview') {
  document.querySelector('#breadcrumb').textContent = view === 'team' ? 'Team & access' : view.charAt(0).toUpperCase() + view.slice(1);
  document.querySelectorAll('[data-view]').forEach(button => { const selected=button.dataset.view===view; button.classList.toggle('active',selected); if(selected)button.setAttribute('aria-current','page'); else button.removeAttribute('aria-current'); });
  let content = '';
  if (view === 'overview') content = `<div class="stats-grid"><article class="stat"><div class="stat-top">Registered nodes <span>◎</span></div><strong>—</strong><small>Inventory not connected</small></article><article class="stat"><div class="stat-top">Available regions <span>⌖</span></div><strong>—</strong><small>Awaiting node locations</small></article><article class="stat"><div class="stat-top">Latest health check <span>⌁</span></div><strong>—</strong><small>No checks have run</small></article><article class="stat"><div class="stat-top">Your access <span>♙</span></div><strong>Admin</strong><small>Initial operator account</small></article></div><div class="panels">${panel('Network inventory', 'NO LIVE DATA', empty('◎', 'Your network starts here.', 'When node reporting is connected, locations and availability will appear here.', 'Explore nodes', 'nodes'))}${panel('Next up for operations', 'FOUNDATION', `<div class="roadmap"><div class="roadmap-item"><span class="roadmap-index">01</span><div><h3>Connect your nodes</h3><p>Register server identities, regions, and reporting endpoints.</p></div></div><div class="roadmap-item"><span class="roadmap-index">02</span><div><h3>Establish health checks</h3><p>Define reachability tests and meaningful status signals.</p></div></div><div class="roadmap-item"><span class="roadmap-index">03</span><div><h3>Bring your team aboard</h3><p>Invite operators with scoped roles and permissions.</p></div></div></div>`)}</div>`;
  if (view === 'nodes') content = panel('Node inventory', '0 REGISTERED IN THIS PROTOTYPE', `<div class="table-scroll"><table><thead><tr><th>NODE</th><th>LOCATION</th><th>STATUS</th><th>LAST REPORT</th></tr></thead></table></div>${empty('◎','No nodes connected yet.','This dashboard does not discover, probe, or change your existing VPN servers. Node registration and reporting will be added next.','Node setup plan','node-plan')}`);
  if (view === 'diagnostics') content = panel('Availability checks', 'NOT CONNECTED', empty('⌁','Ready for your first signal.','Future checks will show whether registered nodes are reachable. There are no live diagnostic actions in this release.','View planned checks','checks')) + `<div class="role-grid"><article class="role-card"><small>PLANNED / 01</small><h3>Reachability</h3><p>Check the availability of registered endpoints.</p></article><article class="role-card"><small>PLANNED / 02</small><h3>Response time</h3><p>Record test results and compare signals over time.</p></article><article class="role-card"><small>PLANNED / 03</small><h3>Report freshness</h3><p>Identify nodes whose self-reported statistics have stopped arriving.</p></article></div>`;
  if (view === 'team') content = panel('Initial operator', 'ACCOUNT', `<div class="table-scroll"><table><thead><tr><th>MEMBER</th><th>WORKSPACE LABEL</th><th>ACCOUNT</th></tr></thead><tbody><tr><td>Workspace administrator<small>Assigned operator account</small></td><td><span class="badge">ADMIN</span></td><td>Signed in</td></tr></tbody></table></div><div class="section-note">This release shows the intended access model. Invitations, server-verified permissions, and role assignment are not implemented yet.</div>`) + `<div class="page-head"><div><h1>Room for your team.</h1><p>Proposed roles for the next phase.</p></div><button class="secondary" data-action="invite">Invite a teammate →</button></div><div class="role-grid"><article class="role-card"><small>PROPOSED ROLE</small><h3>Administrator</h3><p>Manage the business workspace, members, and access policies.</p></article><article class="role-card"><small>PROPOSED ROLE</small><h3>Developer</h3><p>Investigate node health and work on permitted technical systems.</p></article><article class="role-card"><small>PROPOSED ROLE</small><h3>Viewer</h3><p>Read permitted dashboards and reports without changing configuration.</p></article></div>`;
  if (view === 'notes') content = panel('Operations notebook', 'NOT CONNECTED', empty('≡','A place for the details.','Runbooks, node notes, and deployment decisions will live here. Notes are not stored or shared in this release.','Plan your notebook','notebook'));
  document.querySelector('#page-content').innerHTML = head(view) + content;
}
function notify(text) { document.querySelector('.toast')?.remove(); clearTimeout(toastTimer); const toast=document.createElement('div');toast.className='toast';toast.setAttribute('role','status');toast.textContent=text;document.body.append(toast);toastTimer=setTimeout(()=>toast.remove(),7000); }
function showError(error, providerName) {
 const code = error?.code || '';
 const messages = {
  'auth/unauthorized-domain': 'SkyLink’s website domain needs to be authorized in Firebase before website sign-in can complete.',
  'auth/operation-not-allowed': 'This sign-in method is not enabled for this Firebase project.',
  'auth/popup-blocked': 'Your browser blocked the sign-in window. Allow pop-ups for SkyLink and try again.',
  'auth/account-exists-with-different-credential': 'An account already exists with this email. Sign in with its original method first.',
  'auth/invalid-oauth-client-id': 'Apple website sign-in still needs its Services ID configured in Firebase.',
  'auth/invalid-credential': 'The sign-in provider could not verify this account. Please try again.',
  'auth/network-request-failed': 'Unable to reach sign-in. Check your connection and try again.',
  'auth/too-many-requests': 'Too many attempts. Please try again later.'
 };
 if (['auth/popup-closed-by-user','auth/cancelled-popup-request'].includes(code)) return;
 errorBox.textContent = code === 'auth/operation-not-allowed' && providerName === 'Apple'
  ? 'Apple sign-in is not configured for this website yet. Please contact SkyLink support.'
  : messages[code] || 'Sign-in could not complete. Please try again.';
 errorBox.hidden = false;
}
function setBusy(value) {
 authBusy = value;
 document.querySelectorAll('.provider').forEach(button => button.disabled = value);
 const status = document.querySelector('#auth-loading');
 status.textContent = value ? 'Signing in…' : '';
 status.hidden = !value;
}
async function signOut() {
 try { await firebaseSignOut(auth); } catch(error) { showError(error); }
}
async function authenticate(action, providerName) {
 if (authBusy) return;
 errorBox.hidden = true;
 setBusy(true);
 try { await action(); }
 catch(error) { showError(error, providerName); }
 finally { setBusy(false); }
}
document.querySelector('#google-sign-in').addEventListener('click', () => authenticate(() => {
 const provider = new GoogleAuthProvider();
 provider.setCustomParameters({ prompt: 'select_account' });
 return signInWithPopup(auth, provider);
}, 'Google'));
document.querySelector('#apple-sign-in').addEventListener('click', () => authenticate(() => {
 const provider = new OAuthProvider('apple.com');
 provider.addScope('email'); provider.addScope('name');
 return signInWithPopup(auth, provider);
}, 'Apple'));
document.querySelector('#pending-sign-out').addEventListener('click', signOut);
document.querySelector('#copy-uid').addEventListener('click', async () => {
 try { await navigator.clipboard.writeText(currentAccount?.uid || ''); notify('Account ID copied.'); }
 catch { document.querySelector('#account-uid').select(); }
});
try { await setPersistence(auth, inMemoryPersistence); }
catch(error) { showError(error); }
onAuthStateChanged(auth, async user => {
 const revision = ++authRevision;
 currentAccount = user;
 document.querySelector('#auth-loading').hidden = true;
 dashboard.hidden = true; login.hidden = false; pending.hidden = true;
 document.querySelector('.social-logins').hidden = !!user;
 if (!user) { setBusy(false); return; }
 try {
  const token = await user.getIdTokenResult();
  if (revision !== authRevision) return;
  // This static prototype has no private operational data. Future APIs must
  // independently verify Firebase tokens and admin claims on the server.
  const allowed = mayOpenWorkspace(user, token.claims);
  if (!allowed) {
   pending.hidden = false;
   document.querySelector('#account-uid').value = user.uid;
   return;
  }
  document.querySelector('#account-email').textContent = user.email || user.displayName || 'Administrator';
  render(); login.hidden = true; dashboard.hidden = false; window.scrollTo(0,0);
 } catch(error) { if (revision === authRevision) showError(error); }
});

document.querySelector('#sign-out').addEventListener('click',()=>signOut());
document.querySelectorAll('[data-view]').forEach(button=>button.addEventListener('click',()=>render(button.dataset.view)));
document.querySelector('#page-content').addEventListener('click',event=>{const action=event.target.closest('[data-action]')?.dataset.action;if(!action)return;if(action==='nodes')return render('nodes');notify({ 'node-plan':'Next phase: node registration, location metadata, and authenticated self-reporting.', checks:'Planned: endpoint reachability, response time, and last-report checks. No test has been started.', invite:'Team invitations are planned. No invitation has been sent.', notebook:'Shared operational notes and runbooks are planned. Nothing is stored yet.' }[action]);});

}
