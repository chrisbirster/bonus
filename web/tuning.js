// The WASM module owns the values, validation and gameplay behavior.
export const controls = [
  {
    "id": 0,
    "key": "tree_scale",
    "label": "Tree scale",
    "min": 0.5,
    "max": 3,
    "step": 0.05,
    "unit": "×"
  },
  {
    "id": 1,
    "key": "stump_scale",
    "label": "Stump scale",
    "min": 0.5,
    "max": 3,
    "step": 0.05,
    "unit": "×"
  },
  {
    "id": 2,
    "key": "boulder_scale",
    "label": "Boulder scale",
    "min": 0.5,
    "max": 3,
    "step": 0.05,
    "unit": "×"
  },
  {
    "id": 3,
    "key": "bank_degrees",
    "label": "Camera banking",
    "min": 0,
    "max": 40,
    "step": 0.1,
    "unit": "°"
  },
  {
    "id": 4,
    "key": "field_width",
    "label": "Playable field width",
    "min": 2,
    "max": 12,
    "step": 0.2,
    "unit": ""
  },
  {
    "id": 5,
    "key": "steering_speed",
    "label": "Steering speed",
    "min": 1,
    "max": 7,
    "step": 0.1,
    "unit": ""
  },
  {
    "id": 6,
    "key": "downhill_speed",
    "label": "Downhill speed",
    "min": 5,
    "max": 40,
    "step": 1,
    "unit": ""
  },
  {
    "id": 7,
    "key": "active_objects",
    "label": "Active objects",
    "min": 4,
    "max": 40,
    "step": 2,
    "unit": ""
  },
  {
    "id": 8,
    "key": "jump_duration",
    "label": "Jump duration",
    "min": 0.3,
    "max": 1.5,
    "step": 0.05,
    "unit": "s"
  },
  {
    "id": 9,
    "key": "camera_follow",
    "label": "Camera follow",
    "min": 0,
    "max": 1,
    "step": 0.01,
    "unit": ""
  }
];
export const storageKey = "bonus.tuning.v1";
export function snapshot(game) {
  return Object.fromEntries(controls.map(c => [c.key, Number(game.get_tuning(c.id).toFixed(6))]));
}
export function restore(game, data) {
  if (!data || typeof data !== "object") return;
  for (const c of controls) {
    if (Object.hasOwn(data,c.key) && Number.isFinite(data[c.key])) game.set_tuning(c.id,data[c.key]);
  }
}
function display(c,value) {
  if (c.key === "camera_follow") return Math.round(value * 100) + "%";
  return Number(value.toFixed(c.step >= 1 ? 0 : 2)) + c.unit;
}
export function mountTuning(game,clearInput) {
  const panel = document.getElementById("tuning-panel");
  const toggle = document.getElementById("tuning-toggle");
  const fields = document.getElementById("tuning-fields");
  const feedback = document.getElementById("tuning-feedback");
  const json = document.getElementById("tuning-json");
  const canvas = document.getElementById("game");
  const rows = [];
  function sync() {
    for (const {c,input,output} of rows) {
      const value = game.get_tuning(c.id);
      input.value = String(value);
      output.textContent = display(c,value);
    }
    json.value = JSON.stringify(snapshot(game),null,2);
  }
  try {
    const saved = localStorage.getItem(storageKey);
    if (saved) restore(game,JSON.parse(saved));
  } catch { feedback.textContent = "Local settings unavailable."; }
  for (const c of controls) {
    const label = document.createElement("label");
    label.className = "tuning-row";
    const name = document.createElement("span"); name.textContent = c.label;
    const output = document.createElement("output");
    const input = document.createElement("input");
    input.type = "range"; input.min = c.min; input.max = c.max; input.step = c.step;
    input.id = "tuning-" + c.key;
    label.htmlFor = input.id; output.setAttribute("for",input.id);
    label.append(name,output,input); fields.append(label);
    rows.push({c,input,output});
    input.addEventListener("input",() => {
      const value = Number(input.value);
      if (c.key === "active_objects") {
        output.textContent = display(c,value) + " (release to apply)";
        return;
      }
      game.set_tuning(c.id,value); sync();
    });
    if (c.key === "active_objects") input.addEventListener("change",() => {
      game.set_tuning(c.id,Number(input.value)); sync();
      feedback.textContent = "Obstacle layout refreshed; score retained.";
    });
  }
  function show(open) {
    panel.hidden = !open;
    toggle.setAttribute("aria-expanded",String(open));
    clearInput();
    if (!open) canvas.focus();
  }
  toggle.addEventListener("click",() => show(panel.hidden));
  document.getElementById("tuning-close").addEventListener("click",() => show(false));
  document.getElementById("tuning-play").addEventListener("click",() => { clearInput(); canvas.focus(); });
  panel.addEventListener("focusin",clearInput);
  document.getElementById("tuning-reset").addEventListener("click",() => {
    game.reset_tuning(); sync();
    try { localStorage.removeItem(storageKey); } catch {}
    feedback.textContent = "Defaults restored.";
  });
  document.getElementById("tuning-save").addEventListener("click",() => {
    try { localStorage.setItem(storageKey,JSON.stringify(snapshot(game))); feedback.textContent = "Saved for this browser."; }
    catch { feedback.textContent = "Could not save; copy settings instead."; }
  });
  document.getElementById("tuning-copy").addEventListener("click",async () => {
    sync();
    try { await navigator.clipboard.writeText(json.value); feedback.textContent = "Settings copied."; }
    catch { json.hidden = false; json.focus(); json.select(); feedback.textContent = "Select and copy the JSON below."; }
  });
  sync();
  return { toggle: () => show(panel.hidden), contains: node => node instanceof Node && panel.contains(node) };
}
