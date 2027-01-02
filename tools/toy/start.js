'use strict';
(() => {
  const stage = document.getElementById('stage');
  const canvas = document.getElementById('canvas');
  const loading = document.getElementById('loading');
  const status = document.getElementById('statusText');
  const bar = document.getElementById('progress');
  const retry = document.getElementById('retry');
  const fit = () => {
    const w = stage.clientWidth, h = stage.clientHeight;
    if (!w || !h) return;
    const portrait = h > w;
    const width = portrait ? 800 : 1280, height = portrait ? 1280 : 800;
    const scale = Math.min(w / width, h / height);
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    canvas.style.width = Math.floor(width * scale) + 'px';
    canvas.style.height = Math.floor(height * scale) + 'px';
  };
  fit();
  window.addEventListener('resize',fit);
  if (window.ResizeObserver) new ResizeObserver(fit).observe(stage);
  canvas.addEventListener('contextmenu',e => e.preventDefault());
  retry.onclick = () => location.reload();
  let timer;
  function watchdog() {
    clearTimeout(timer);
    timer = setTimeout(() => fail('加载超时，请检查网络后重试。'), 60000);
  }
  function fail(message) {
    clearTimeout(timer);
    loading.hidden = false;
    bar.hidden = true;
    status.textContent = message;
    retry.hidden = false;
  }
  async function boot() {
    if (typeof Engine === 'undefined') return fail('引擎加载失败，请检查网络后重试。');
    if (typeof WebAssembly === 'undefined' || !Engine.isWebGLAvailable(2))
      return fail('当前环境需要支持 WebGL 2 和 WebAssembly，请更换浏览器或启用硬件加速。');
    watchdog();
    // Some embedded browsers expose indexedDB but deny or stall open().
    const storage = await new Promise(resolve => {
      const timeout = setTimeout(() => resolve(false), 2000);
      try {
        const req = indexedDB.open('MRevenger-Fight-storage-check');
        req.onblocked = req.onerror = () => resolve(false);
        req.onsuccess = () => {
          clearTimeout(timeout);
          req.result.close();
          resolve(true);
        };
      } catch (err) { resolve(false); }
    });
    const persistentPaths = storage ? ['/userfs'] : [];
    const engine = new Engine({
      persistentPaths,
      canvas, canvasResizePolicy:0, executable:'./index', experimentalVK:true,
      ensureCrossOriginIsolationHeaders:false, focusCanvas:true,
      fileSizes:PACK_SIZES,
      onProgress(loaded,total) {
        watchdog();
        if (!total) return;
        const pct = Math.min(100,Math.floor(100*loaded/total));
        bar.value = pct;
        status.textContent = pct < 100 ? '正在加载资源 · '+pct+'%' : '正在布置竞技场…';
      }
    });
    await engine.startGame();
    fit();
    clearTimeout(timer);
    loading.hidden = true;
    canvas.focus({preventScroll:true});
  }
  boot().catch(error => {
    console.error(error);
    const msg = String(error);
    if (/wasm|CompileError|WebAssembly/i.test(msg) && !/download|HTTP/.test(msg))
      fail('当前浏览器无法运行游戏引擎，请更新系统 WebView 或浏览器后重试。');
    else fail('游戏资源加载失败，请检查网络后重试。');
  });
})();