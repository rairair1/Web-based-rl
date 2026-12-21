// Shows the error message after a failed sign-in.
if (new URLSearchParams(location.search).has('error')) document.getElementById('error').hidden = false;

// In the iOS app, offer a way back to the server list (this is a classic
// script, so it talks to the app's message handler directly).
const appBridge = window.webkit?.messageHandlers?.rlweb;
if (appBridge && window.rlwebNative) {
  const button = document.getElementById('app-servers');
  button.hidden = false;
  button.addEventListener('click', () => appBridge.postMessage({ type: 'close' }));
}
