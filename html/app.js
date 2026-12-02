// vanta-recyclejob page: the materials counter. Counts and prices shown here come from the server, and
// the server checks every sale again (where you are, what you carry, its own price).
(() => {
    const $ = (s) => document.querySelector(s);
    const esc = (t) => String(t ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
    const IN_GAME = typeof window.GetParentResourceName === 'function';
    const post = (event, data) =>
        IN_GAME
            ? fetch(`https://${GetParentResourceName()}/${event}`, { method: 'POST', body: JSON.stringify(data || {}) })
                .then((r) => r.json()).catch(() => ({}))
            : Promise.resolve(window.CounterPreview ? window.CounterPreview(event, data) : {});

    const money = (n) => '$' + Math.round(Number(n) || 0).toLocaleString('en-US');
    const image = (file) => (file && /^[\w.-]+$/.test(file) ? `nui://vanta-inventory/html/images/${file}` : '');

    let view = null; // { items, labels }

    function render() {
        const el = $('#counter');
        el.classList.toggle('is-hidden', !view);
        if (!view) return;
        const L = view.labels || {};
        const items = view.items || [];
        el.innerHTML = `
            <div class="v-panel ctr__card">
                <header class="ctr__head">
                    <div><span class="v-eyebrow">${esc(L.subtitle)}</span><h3>${esc(L.title)}</h3></div>
                    <button type="button" class="ctr__close" data-close title="Close">&times;</button>
                </header>
                <div class="ctr__list">
                    ${items.map((it, i) => `
                        <div class="ctr__row">
                            <div class="ctr__art">${image(it.image) ? `<img src="${esc(image(it.image))}" alt="">` : ''}</div>
                            <div class="ctr__name">
                                <strong>${esc(it.label)} <span class="v-faint v-num">×${esc(it.count)}</span></strong>
                                <small><b>${esc(money(it.price))}</b> ${esc(L.each)}</small>
                            </div>
                            <div class="ctr__act">
                                <input class="v-input v-num" type="number" min="1" max="${Number(it.count) || 1}" value="${Number(it.count) || 1}" data-amount="${i}" aria-label="${esc(L.amount)}">
                                <button type="button" class="v-btn v-btn--primary" data-sell="${i}">${esc(L.sell)}</button>
                            </div>
                        </div>`).join('') || `<p class="ctr__empty">${esc(L.empty)}</p>`}
                </div>
            </div>`;
    }

    let selling = false;
    $('#counter').addEventListener('click', (e) => {
        if (e.target.closest('[data-close]')) return close();
        const btn = e.target.closest('[data-sell]');
        if (!btn || selling || !view) return;
        const i = Number(btn.dataset.sell);
        const it = view.items[i];
        const input = document.querySelector(`[data-amount="${i}"]`);
        const amount = Math.floor(Number(input && input.value));
        if (!it || !(amount > 0)) return;
        selling = true;
        post('sell', { item: it.name, amount }).then((r) => {
            selling = false;
            // an empty Lua table can arrive as {} instead of []
            if (r && r.items && typeof r.items === 'object' && view) {
                view.items = Array.isArray(r.items) ? r.items : Object.values(r.items);
                render();
            }
        });
    });

    function close() {
        view = null;
        render();
        post('close');
    }

    window.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && view) close();
    });

    window.addEventListener('message', (e) => {
        const d = e.data || {};
        if (d.action === 'open') { view = { items: (d.data && d.data.items) || [], labels: (d.data && d.data.labels) || {} }; render(); }
        if (d.action === 'close') { view = null; render(); }
    });

    // Outside the game: sample data to check the layout
    if (!IN_GAME) {
        document.body.style.background = 'linear-gradient(180deg, #4b5563, #1f2937)';
        const items = [
            { name: 'metalscrap', label: 'Metal Scrap', image: 'metalscrap.png', price: 2, count: 14 },
            { name: 'copper', label: 'Copper', image: 'copper.png', price: 2, count: 6 },
            { name: 'glass', label: 'Glass <b>escaped</b>', image: 'glass.png', price: 2, count: 3 },
        ];
        window.CounterPreview = (event, data) => {
            if (event !== 'sell') return {};
            const it = items.find((x) => x.name === data.item);
            if (it) it.count -= Math.min(it.count, data.amount);
            return { items: items.filter((x) => x.count > 0) };
        };
        window.postMessage({ action: 'open', data: { items, labels: { title: 'Materials Counter', subtitle: 'The dock worker buys recycled materials', sell: 'Sell', each: 'each', empty: 'You Have Nothing To Sell', amount: 'Amount' } } }, '*');
    }

    // Accent colour from vanta-core
    if (IN_GAME) {
        fetch(`https://${GetParentResourceName()}/vantaAccent`, { method: 'POST', body: '{}' })
            .then((r) => r.json())
            .then((d) => {
                if (d && typeof d.accent === 'string' && /^#[0-9a-f]{3,8}$/i.test(d.accent)) {
                    document.documentElement.style.setProperty('--v-accent', d.accent);
                }
            })
            .catch(() => {});
    }
})();
