(function () {
  const THEME_KEY = "px_theme";
  const NOTES_KEY = "px_notes";

  const root = document.documentElement;
  const themeToggle = document.getElementById("theme-toggle");
  const themeLabel = document.getElementById("theme-label");

  const noteForm = document.getElementById("note-form");
  const noteInput = document.getElementById("note-input");t");
  const noteCount = document.getElementById("note-count");
  const clearNotesBtn = document.getElementById("clear-notes");

  function applyTheme(theme) {
    root.setAttribute("data-theme", theme);
    themeLabel.textContent = theme === "dark" ? "Light" : "Dark";
    localStorage.setItem(THEME_KEY, theme);
  }

  const savedTheme = localStorage.getItem(THEME_KEY);
  const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
  applyTheme(savedTheme || (prefersDark ? "dark" : "light"));

  themeToggle.addEventListener("click", () => {
    const current = root.getAttribute("data-theme") === "dark" ? "dark" : "light";
    applyTheme(current === "dark" ? "light" : "dark");
  });

  function loadNotes() {
    try {
      const raw = localStorage.getItem(NOTES_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Array.isArray(parsed)) return parsed;
      }
    } catch (_) {
      // Ignore invalid stored state and fall back to starter items.
    }
    return [
      { id: 1, text: "Open http://localhost:8081 in your browser", done: true },
      { id: 2, text: "Customize index.html, styles.css, and app.js", done: false }
    ];
  }

  let notes = loadNotes();

  function saveNotes() {
    localStorage.setItem(NOTES_KEY, JSON.stringify(notes));
  }

  function renderNotes() {
    noteList.innerHTML = "";
    notes.forEach((note) => {
      const li = document.createElement("li");
      li.className = note.done ? "note-item done" : "note-item";

      const label = document.createElement("label");
      const checkbox = document.createElement("input");
      checkbox.type = "checkbox";
      checkbox.checked = Boolean(note.done);
      checkbox.addEventListener("change", () => {
        note.done = checkbox.checked;
        saveNotes();
        renderNotes();
      });

      const span = document.createElement("span");
      span.textContent = note.text;

      label.appendChild(checkbox);
      label.appendChild(span);

      const removeBtn = document.createElement("button");
      removeBtn.type = "button";
      removeBtn.className = "btn btn-ghost";
      removeBtn.textContent = "Remove";
      removeBtn.addEventListener("click", () => {
        notes = notes.filter((n) => n.id !== note.id);
        saveNotes();
        renderNotes();
      });

      li.appendChild(label);
      li.appendChild(removeBtn);
      noteList.appendChild(li);
    });

    const total = notes.length;
    noteCount.textContent = total === 1 ? "1 item" : `${total} items`;
  }

  noteForm.addEventListener("submit", (event) => {
    event.preventDefault();
    const text = noteInput.value.trim();
    if (!text) return;
    notes.push({ id: Date.now(), text, done: false });
    noteInput.value = "";
    saveNotes();
    renderNotes();
  });

  clearNotesBtn.addEventListener("click", () => {
    notes = [];
    saveNotes();
    renderNotes();
  });

  renderNotes();
})();
