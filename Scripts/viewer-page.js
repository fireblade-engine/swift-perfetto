// Starts Perfetto's viewer inside one page: answers every file the viewer asks for from the page itself.
async function start() {
  const recording = document.getElementById('recording');
  if (!recording) {
    document.body.textContent = 'This page has no recording in it.';
    return;
  }
  const root = 'https://viewer.invalid/'; // never contacted
  const types = {js: 'text/javascript', css: 'text/css', wasm: 'application/wasm', json: 'application/json', png: 'image/png', woff2: 'font/woff2'};
  const bytes = (element) => {
    const text = atob(element.textContent);
    const result = new Uint8Array(text.length); // filled in a loop, because Uint8Array.from can't take a text of 100 MB
    for (let index = 0; index < text.length; index++) result[index] = text.charCodeAt(index);
    return result;
  };
  const urls = new Map([[root + 'recording', URL.createObjectURL(new Blob([bytes(recording)]))]]);
  for (const element of document.querySelectorAll('script[data-name]')) {
    const name = element.dataset.name;
    const content = new Response(new Blob([bytes(element)]).stream().pipeThrough(new DecompressionStream('gzip')));
    urls.set(root + name, URL.createObjectURL(new Blob([await content.arrayBuffer()], {type: types[name.split('.').pop()]})));
    element.remove();
  }
  recording.remove();
  const inPage = (url) => urls.get(String(url)) ?? url;

  for (const [type, name] of [[HTMLLinkElement, 'href'], [HTMLImageElement, 'src'], [HTMLScriptElement, 'src']]) {
    const property = Object.getOwnPropertyDescriptor(type.prototype, name);
    Object.defineProperty(type.prototype, name, {...property, set(url) { property.set.call(this, inPage(url)); }});
  }
  const setAttribute = Element.prototype.setAttribute;
  Element.prototype.setAttribute = function (name, value) { setAttribute.call(this, name, name === 'src' || name === 'href' ? inPage(value) : value); };
  const open = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url, ...rest) { open.call(this, method, inPage(url), ...rest); };
  const webFetch = fetch;
  globalThis.fetch = (url, options) => webFetch(inPage(url), options);
  globalThis.Worker = class extends Worker { constructor(url, options) { super(inPage(url), options); } };

  // Browsers may refuse storage to a page opened from a file. Settings last as long as the page.
  const storage = () => {
    const items = new Map();
    return {
      getItem: (key) => items.get(String(key)) ?? null,
      setItem: (key, value) => void items.set(String(key), String(value)),
      removeItem: (key) => void items.delete(String(key)),
      clear: () => items.clear(),
      key: (index) => [...items.keys()][index] ?? null,
      get length() { return items.size; },
    };
  };
  for (const name of ['localStorage', 'sessionStorage']) Object.defineProperty(globalThis, name, {value: storage(), configurable: true});

  // The viewer adds a policy of its own, which forbids workers from the page. The one at the top of the page is stricter otherwise.
  const append = document.head.appendChild;
  document.head.appendChild = function (node) { return node.httpEquiv === 'Content-Security-Policy' ? node : append.call(this, node); };

  // Embedded, the viewer has no cookie banner, no analytics and no sharing. All lanes start open.
  const commands = encodeURIComponent(JSON.stringify([{id: 'dev.perfetto.ExpandTracksByRegex', args: ['.*']}]));
  history.replaceState(null, '', `#!/?mode=embedded&url=${root}recording&startupCommands=${commands}`);
  globalThis.__GLOBAL_ASSET_ROOT__ = root;
  Object.defineProperty(document, 'currentScript', {value: {tagName: 'SCRIPT', src: root + 'frontend_bundle.js'}, configurable: true});
  const script = document.createElement('script');
  script.src = root + 'frontend_bundle.js';
  document.head.append(script);
}

addEventListener('DOMContentLoaded', () => start().catch((error) => { document.body.textContent = `The recording can't be shown. ${error}`; }));
