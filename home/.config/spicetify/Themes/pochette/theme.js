// Pochette — donne à Spotify les couleurs du morceau en cours.
// Lit la pochette affichée dans la barre de lecture, la pose en fond flouté
// (variable --pochette-cover) et en tire une couleur d'accent.
(function pochette() {
    const root = document.documentElement;
    let current = "";

    function toHsl(r, g, b) {
        r /= 255; g /= 255; b /= 255;
        const max = Math.max(r, g, b), min = Math.min(r, g, b);
        const l = (max + min) / 2, d = max - min;
        let h = 0, s = 0;
        if (d > 0) {
            s = d / (1 - Math.abs(2 * l - 1));
            if (max === r) h = ((g - b) / d) % 6;
            else if (max === g) h = (b - r) / d + 2;
            else h = (r - g) / d + 4;
            h = (h * 60 + 360) % 360;
        }
        return [h, s, l];
    }

    function toRgb(h, s, l) {
        const c = (1 - Math.abs(2 * l - 1)) * s;
        const x = c * (1 - Math.abs(((h / 60) % 2) - 1));
        const m = l - c / 2;
        const [r, g, b] = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x]
            : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x];
        return [r + m, g + m, b + m].map(v => Math.round(v * 255));
    }

    // La teinte la plus présente parmi les pixels colorés, ramenée à une
    // clarté lisible sur fond sombre.
    function accentFrom(img) {
        const n = 24;
        const canvas = document.createElement("canvas");
        canvas.width = canvas.height = n;
        const ctx = canvas.getContext("2d", { willReadFrequently: true });
        ctx.drawImage(img, 0, 0, n, n);
        const data = ctx.getImageData(0, 0, n, n).data;
        const bins = new Array(24).fill(0).map(() => ({ w: 0, s: 0 }));
        for (let i = 0; i < data.length; i += 4) {
            const [h, s, l] = toHsl(data[i], data[i + 1], data[i + 2]);
            if (s < 0.18 || l < 0.12 || l > 0.92) continue;
            const w = s * (1 - Math.abs(l - 0.5));
            const bin = bins[Math.floor(h / 15) % 24];
            bin.w += w;
            bin.s += s * w;
        }
        let best = -1;
        bins.forEach((b, i) => { if (b.w > 0 && (best < 0 || b.w > bins[best].w)) best = i; });
        if (best < 0) return null; // pochette en noir et blanc : on garde l'accent du thème
        const sat = Math.min(0.78, Math.max(0.5, bins[best].s / bins[best].w));
        return [toRgb(best * 15 + 7.5, sat, 0.74), toRgb(best * 15 + 7.5, sat, 0.82)];
    }

    function hex(rgb) {
        return "#" + rgb.map(v => v.toString(16).padStart(2, "0")).join("");
    }

    function apply(url) {
        root.style.setProperty("--pochette-cover", `url("${url}")`);
        const img = new Image();
        img.crossOrigin = "anonymous";
        img.onload = () => {
            let pair = null;
            try { pair = accentFrom(img); } catch (e) { /* image protégée : pas d'accent */ }
            const names = ["button", "button-active", "equalizer"];
            if (!pair) {
                names.forEach(n => {
                    root.style.removeProperty(`--spice-${n}`);
                    root.style.removeProperty(`--spice-rgb-${n}`);
                });
                return;
            }
            [pair[0], pair[1], pair[0]].forEach((rgb, i) => {
                root.style.setProperty(`--spice-${names[i]}`, hex(rgb));
                root.style.setProperty(`--spice-rgb-${names[i]}`, rgb.join(","));
            });
        };
        img.src = url;
    }

    function tick() {
        const img = document.querySelector(".Root__now-playing-bar .main-nowPlayingWidget-coverArt img, .Root__now-playing-bar .cover-art-image, .Root__now-playing-bar img");
        const url = img && img.src ? img.src : "";
        if (url && url !== current) {
            current = url;
            apply(url);
        }
    }

    setInterval(tick, 1200);
    tick();
})();
