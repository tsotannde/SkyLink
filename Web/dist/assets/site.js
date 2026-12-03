'use strict';
const toggle = document.querySelector('#preview-toggle');
const label = document.querySelector('#connection-label');
const connection = document.querySelector('.app-connection');
toggle.addEventListener('click', () => {
  const connected = toggle.getAttribute('aria-pressed') !== 'true';
  toggle.setAttribute('aria-pressed', String(connected));
  toggle.setAttribute('aria-label', `${connected ? 'Disconnect' : 'Connect'} the illustrative preview`);
  label.textContent = connected ? 'Connected' : 'Disconnected';
  connection.classList.toggle('is-off', !connected);
  document.querySelector('#protection-title').textContent = connected ? 'Connection protected' : 'VPN is disconnected';
  document.querySelector('#protection-detail').textContent = connected ? 'Encrypted VPN tunnel' : 'Tap to add protection';
});
