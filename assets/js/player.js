// Loads the Unity WebGL build described by jouer/build.json into #unity-canvas.
// build.json is written by tools/publish-build.sh; when it is missing, the page says
// the game is not published yet instead of failing.
(function () {
    "use strict";

    const $ = (id) => document.getElementById(id);
    const canvas = $("unity-canvas");
    const startOverlay = $("start-overlay");
    const loadingOverlay = $("loading-overlay");
    const errorOverlay = $("error-overlay");
    const startButton = $("start-button");
    const fullscreenButton = $("fullscreen-button");

    let build = null;
    let unityInstance = null;

    if (/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent)) {
        $("mobile-warning").hidden = false;
    }

    function showError(message) {
        startOverlay.hidden = true;
        loadingOverlay.hidden = true;
        errorOverlay.hidden = false;
        $("error-message").textContent = message;
    }

    function setProgress(ratio) {
        const pct = Math.round(ratio * 100);
        $("progress-fill").style.width = pct + "%";
        $("progress-label").textContent = pct < 100 ? "Chargement... " + pct + "%" : "Démarrage...";
    }

    function formatSize(bytes) {
        return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + " Mo" : Math.ceil(bytes / 1024) + " Ko";
    }

    // Build file paths in build.json are relative to the jouer/ page.
    function url(file) {
        return file ? "Build/" + file + (build.version ? "?v=" + encodeURIComponent(build.version) : "") : undefined;
    }

    function loadScript(src) {
        return new Promise((resolve, reject) => {
            const script = document.createElement("script");
            script.src = src;
            script.onload = resolve;
            script.onerror = () => reject(new Error("Impossible de charger " + src));
            document.body.appendChild(script);
        });
    }

    async function start() {
        startOverlay.hidden = true;
        loadingOverlay.hidden = false;
        setProgress(0);

        try {
            await loadScript(url(build.loader));
            const config = {
                dataUrl: url(build.data),
                frameworkUrl: url(build.framework),
                codeUrl: url(build.code),
                streamingAssetsUrl: "StreamingAssets",
                companyName: build.companyName || "Sérénade Obscure",
                productName: build.productName || "Hall de l'Humanité",
                productVersion: build.productVersion || "",
                // Unity's own warning/error banners: route them to the page instead.
                showBanner: (msg, type) => {
                    if (type === "error") showError(msg);
                    else console.warn(msg);
                },
            };
            if (build.symbols) config.symbolsUrl = url(build.symbols);

            unityInstance = await createUnityInstance(canvas, config, setProgress);
            loadingOverlay.hidden = true;
            fullscreenButton.disabled = false;
            canvas.focus();
        } catch (err) {
            console.error(err);
            showError("Le jeu n'a pas pu démarrer : " + (err && err.message ? err.message : err)
                + ". Essaie de recharger la page, ou un navigateur récent (Chrome, Firefox, Edge).");
        }
    }

    // Give keyboard focus back to the game when it is clicked.
    canvas.addEventListener("mousedown", () => canvas.focus());

    fullscreenButton.addEventListener("click", () => {
        if (unityInstance) unityInstance.SetFullscreen(1);
    });

    startButton.addEventListener("click", start);

    fetch("build.json", { cache: "no-store" })
        .then((res) => {
            if (!res.ok) throw new Error("HTTP " + res.status);
            return res.json();
        })
        .then((json) => {
            build = json;
            showBuildInfo();
        })
        .catch(() => {
            const page = document.body.dataset.emptyMessage;
            showError(page || "Le jeu n'est pas encore publié ici. Reviens un peu plus tard !");
        });

    // Version, publication date and time (Paris time, the event's), commit, download size.
    function showBuildInfo() {
        const info = $("build-info");
        const item = (label, value, href) => {
            const span = document.createElement("span");
            span.append(label + " ");
            const b = document.createElement(href ? "a" : "b");
            b.textContent = value;
            if (href) { b.href = href; b.target = "_blank"; b.rel = "noopener"; }
            span.append(b);
            info.append(span);
        };

        if (build.productVersion) item("Version", build.productVersion);
        if (build.publishedAt) {
            // <body data-hide-time> shows the date only (the Nuit de l'Info page)
            const dateOnly = "hideTime" in document.body.dataset;
            const options = dateOnly
                ? { timeZone: "Europe/Paris", dateStyle: "long" }
                : { timeZone: "Europe/Paris", dateStyle: "long", timeStyle: "short" };
            const when = new Date(build.publishedAt).toLocaleString("fr-FR", options);
            item("Mise en ligne le", when + (dateOnly ? "" : " (heure de Paris)"));
        }
        if (build.commit) {
            const href = build.repository ? build.repository.replace(/\/$/, "") + "/commit/" + build.commit : null;
            item("Commit", build.commit.slice(0, 7) + (build.dirty ? " + modifs locales" : ""), href);
        }
        if (build.totalBytes) item("Taille", formatSize(build.totalBytes));
    }
})();
