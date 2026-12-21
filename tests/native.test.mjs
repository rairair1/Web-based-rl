import assert from 'node:assert/strict';
import { afterEach, describe, it } from 'node:test';

import { haptic, isNativeApp, nativeStorage, showServerList } from '../web/js/native.js';

function fakeApp(storage = {}) {
  const posted = [];
  globalThis.webkit = { messageHandlers: { rlweb: { postMessage: (m) => posted.push(m) } } };
  globalThis.rlwebNative = Object.freeze({ platform: 'ios', storage });
  return posted;
}

afterEach(() => {
  delete globalThis.webkit;
  delete globalThis.rlwebNative;
});

describe('native bridge in a browser', () => {
  it('is absent and falls back to vibration', () => {
    assert.equal(isNativeApp(), false);
    assert.equal(nativeStorage(), null);
    const calls = [];
    globalThis.navigator ??= {};
    const before = navigator.vibrate;
    Object.defineProperty(navigator, 'vibrate', { value: (ms) => calls.push(ms), configurable: true });
    haptic();
    Object.defineProperty(navigator, 'vibrate', { value: before, configurable: true });
    assert.deepEqual(calls, [15]);
  });

  it('needs both the message handler and the injected object', () => {
    globalThis.webkit = { messageHandlers: { rlweb: { postMessage() {} } } };
    assert.equal(isNativeApp(), false);
  });
});

describe('native bridge in the iOS app', () => {
  it('reads the Keychain snapshot and posts writes to the app', () => {
    const posted = fakeApp({ 'rlweb.jagexSession:/': '{"JX_SESSION_ID":"a"}' });
    const storage = nativeStorage();
    assert.equal(storage.getItem('rlweb.jagexSession:/'), '{"JX_SESSION_ID":"a"}');
    assert.equal(storage.getItem('missing'), null);

    storage.setItem('rlweb.jagexSession:/sam/', 'x');
    assert.equal(storage.getItem('rlweb.jagexSession:/sam/'), 'x');
    storage.removeItem('rlweb.jagexSession:/');
    assert.equal(storage.getItem('rlweb.jagexSession:/'), null);

    haptic();
    showServerList();
    assert.deepEqual(posted, [
      { type: 'storage.set', key: 'rlweb.jagexSession:/sam/', value: 'x' },
      { type: 'storage.remove', key: 'rlweb.jagexSession:/' },
      { type: 'haptic', style: 'medium' },
      { type: 'close' },
    ]);
  });
});
