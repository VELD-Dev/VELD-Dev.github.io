# VELD-Dev.github.io

Site of **Hall de l'Humanité** (Sérénade Obscure), a Unity game playable in the browser.
Served as-is by GitHub Pages from `main`; there is no build step.

```
index.html              landing page
jouer/                  Nuit de l'Info 2026 version (the one evaluated): index.html, build.json, Build/
jouer-maj/              updated version, clearly marked HORS Nuit de l'Info: same layout
assets/                 css, js (player.js loads the game), images
tools/publish-build.sh  copies a Unity WebGL build into jouer-maj/ (or jouer/ with --ndi)
```

## Publishing a new build of the game

1. In Unity, **Project Settings > Player > WebGL > Publishing Settings**:
   - **Compression Format: Gzip** with **Decompression Fallback** enabled (recommended),
     or Compression Format **Disabled**.
     Brotli/Gzip *without* the fallback does not work on GitHub Pages: Pages cannot send the
     `Content-Encoding` header Unity's pre-compressed files need. The publish script refuses
     such builds.
   - Leave **Data Caching** on, so returning players don't download the game again.
2. Build for WebGL into any folder (outside this repository), e.g. `~/Builds/HallWebGL`.
3. Publish it here. By default this goes to the updated version (`jouer-maj/`), and it records
   the commit of the game repository (`GAME_REPO`, by default the Unity project):
   ```sh
   tools/publish-build.sh ~/Builds/HallWebGL        # optional 2nd argument: version label
   git add -A jouer-maj && git commit -m "Publish game build" && git push
   ```
   `--ndi` publishes to `jouer/` instead, the Nuit de l'Info version; it asks for confirmation,
   since that page is the one being evaluated.
4. After a minute or two it is live at <https://veld-dev.github.io/jouer-maj/>.

Each publish writes a new `version` in `build.json`, which is appended to the file URLs so
browsers and Unity's cache pick up the new build instead of a stale one.

To test locally, serve the folder over HTTP (Unity builds don't run from `file://`):

```sh
python3 -m http.server 8000   # then open http://localhost:8000/jouer/
```

## Git LFS

Not used. A WebGL build of this game is a few dozen MB at most, and GitHub accepts files up to
100 MB in a normal push. Note that GitHub Pages does **not** serve LFS files when it publishes
straight from a branch (it would serve the small LFS pointer files instead), so LFS would also
require switching Pages to a GitHub Actions deployment that checks out with `lfs: true`.
The publish script warns when a file goes over 50 MB; only consider LFS if one nears 100 MB.

The previous Q-Mod site is still in the git history (before this rewrite).
