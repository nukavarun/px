-# PX — Simple Single Page Project

A lightweight, zero-dependency single page web starter served locally on `http://localhost:8081`.

## Project Files
## Project Files
- `index.html` — Page structure and content
- `styles.css` — Styling and light/dark theme variables
- `app.js` — Interactive scratchpad and theme toggle
- `serve.ps1` — Built-in Windows PowerShell static HTTP server (port `8081`)
- `start.cmd` — One-click launcher for `serve.ps1`

### Run Locally


Run the launcher from this folder (or double-click `start.cmd`):

```powershell
.\start.cmd
```

Or run PowerShell directly:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\serve.ps1
```

Then open **http://localhost:8081** in your browser.
