// Bridge to the native iOS app in ios/. In a normal browser none of this is
// present and every function falls back to the web behaviour.
//
// The app injects `window.rlwebNative` (only on its own server's origin) and a
// `rlweb` message handler. Messages are fire-and-forget; the app checks that
// they come from the server's main frame.

function bridge() {
  try {
    const handler = globalThis.webkit?.messageHandlers?.rlweb;
    return handler && globalThis.rlwebNative ? handler : null;
  } catch {
    return null;
  }
}

function post(message) {
  try {
    bridge()?.postMessage(message);
  } catch (err) {
    console.warn('Native bridge message failed:', err);
  }
}

/** True when this page runs inside the iOS app. */
export function isNativeApp() {
  return bridge() !== null;
}

let storage = null;

/**
 * A Storage-like object backed by the iOS Keychain, or null in a browser.
 * Reads come from a snapshot the app injects when the page loads; writes go
 * to the Keychain and to the snapshot, so they are visible immediately.
 */
export function nativeStorage() {
  if (!isNativeApp()) return null;
  if (!storage) {
    const data = new Map(Object.entries(globalThis.rlwebNative.storage || {}));
    storage = {
      getItem: (key) => (data.has(key) ? data.get(key) : null),
      setItem(key, value) {
        value = String(value);
        data.set(key, value);
        post({ type: 'storage.set', key, value });
      },
      removeItem(key) {
        data.delete(key);
        post({ type: 'storage.remove', key });
      },
    };
  }
  return storage;
}

/** A short haptic tap: the Taptic Engine in the app, vibration on Android. */
export function haptic() {
  if (isNativeApp()) post({ type: 'haptic', style: 'medium' });
  else navigator.vibrate?.(15);
}

/** Leaves this server and returns to the app's server list. */
export function showServerList() {
  post({ type: 'close' });
}
