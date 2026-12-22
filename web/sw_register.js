'use strict';

if ('serviceWorker' in navigator) {
  window.addEventListener('load', function () {
    navigator.serviceWorker
      .register('offline_sw.js', { updateViaCache: 'none' })
      .then(function (reg) {
        if (reg && typeof reg.update === 'function') {
          reg.update().catch(function () {});
        }
      })
      .catch(function () {});
  });
}
