import {createUpdater} from "./updates.js?v=0.1.1";
import {createTimer, formatTime} from "./timer.js?v=0.1.1";

const VERSION = "0.1.1";
// Never read, overwrite, or delete any keys from the original Stopword.
const STORAGE_KEY = "stopword.rebuild.timer.v1";
const $ = id => document.getElementById(id);

function loadTimer() {
  try { return JSON.parse(localStorage.getItem(STORAGE_KEY)); }
  catch (_) { return null; }
}
function saveTimer(state) {
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(state)); }
  catch (_) { /* The session remains usable if storage is unavailable. */ }
}

const timer = createTimer(loadTimer(), {onSave: saveTimer});
let frame = 0, settingsOpen = false;

function paintTime(elapsed = timer.elapsed()) {
  const t = formatTime(elapsed);
  $("timeMain").textContent = t.main;
  $("timeFraction").textContent = t.fraction;
  // Longer minute counts must stay within the available screen width.
  const display = $("timeMain").parentElement;
  display.style.setProperty("--time-scale", String(Math.min(1, 8 / t.full.length)));
  const current = $("currentLapTime");
  if (current) current.textContent = formatTime(timer.currentLap(elapsed) ?? 0).full;
}
function tick() {
  frame = 0;
  paintTime();
  if (timer.running() && !settingsOpen) frame = requestAnimationFrame(tick);
}
function renderClock() {
  cancelAnimationFrame(frame);
  frame = 0;
  const running = timer.running();
  const elapsed = timer.elapsed();
  const rows = timer.lapRows(elapsed);
  const ready = !running && rows.length === 0;
  $("startBtn").textContent = running ? "Parar" : "Iniciar";
  $("startBtn").classList.toggle("running", running);
  $("lapBtn").textContent = running || ready ? "Volta" : "Zerar";
  $("lapBtn").disabled = ready;
  $("timerStatus").textContent = running ? "Em andamento" : ready ? "Pronto" : "Pausado";
  $("timerStatus").dataset.state = running ? "running" : ready ? "ready" : "paused";
  $("lapCount").textContent = String(rows.length);
  $("lapsHeading").hidden = ready;
  $("lapList").replaceChildren(...rows.map(row => {
    const li = document.createElement("li");
    const name = document.createElement("span"), value = document.createElement("span");
    name.textContent = "Volta " + row.number;
    value.textContent = formatTime(row.duration).full;
    if (row.current) {
      li.classList.add("current-lap");
      value.id = "currentLapTime";
    }
    li.append(name, value);
    return li;
  }));
  paintTime(elapsed);
  if (running && !settingsOpen) frame = requestAnimationFrame(tick);
}

const updateLabels = {
  idle: "Verificando…", checking: "Verificando…", current: "Atualizado",
  available: "Nova versão disponível", error: "Não foi possível verificar"
};
function updateVersionUI(state) {
  $("versionText").textContent = "v" + state.version;
  $("footerVersion").textContent = "v" + state.version;
  $("updateState").textContent = state.reloading ? "Atualizando…" : updateLabels[state.status];
  $("updateState").dataset.state = state.status;
  $("checkUpdatesBtn").disabled = state.checking || state.reloading;
  $("updateBtn").disabled = state.checking || state.reloading || !state.available;
}
const updater = createUpdater({version: VERSION, onChange: updateVersionUI});

function displayMode() {
  if (navigator.standalone === true || matchMedia("(display-mode: standalone)").matches) {
    return "PWA instalada, modo standalone";
  }
  if (matchMedia("(display-mode: fullscreen)").matches) return "Modo fullscreen";
  return "Navegador, não instalada nesta sessão";
}
function renderDiagnostics() {
  $("displayMode").textContent = displayMode();
  const safe = getComputedStyle($("safeProbe"));
  const measures = [
    ["Modo", displayMode()],
    ["Viewport (inner)", innerWidth + " × " + innerHeight + " px"],
    ["Viewport (documento)", document.documentElement.clientWidth + " × " + document.documentElement.clientHeight + " px"],
    ["Viewport visual", window.visualViewport ? Math.round(visualViewport.width) + " × " + Math.round(visualViewport.height) + " px" : "Indisponível"],
    ["Tela lógica", screen.width + " × " + screen.height + " px"],
    ["Safe area superior", safe.paddingTop],
    ["Safe area direita", safe.paddingRight],
    ["Safe area inferior", safe.paddingBottom],
    ["Safe area esquerda", safe.paddingLeft]
  ];
  $("viewportStats").replaceChildren(...measures.map(([name, value]) => {
    const row = document.createElement("div"), dt = document.createElement("dt"), dd = document.createElement("dd");
    dt.textContent = name;
    dd.textContent = value;
    row.append(dt, dd);
    return row;
  }));
}

function showSettings(open) {
  settingsOpen = open;
  $("clockScreen").hidden = open;
  $("settingsScreen").hidden = !open;
  (open ? $("clockNav") : $("settingsBtn")).removeAttribute("aria-current");
  (open ? $("settingsBtn") : $("clockNav")).setAttribute("aria-current", "page");
  $("backBtn").hidden = !open;
  $("pageTitle").textContent = open ? "Configurações" : "Stopword";
  window.scrollTo(0, 0);
  if (open) {
    cancelAnimationFrame(frame);
    frame = 0;
    renderDiagnostics();
    $("backBtn").focus({preventScroll: true});
  } else {
    renderClock();
    $("clockNav").focus({preventScroll: true});
  }
}

function init() {
  $("settingsBtn").addEventListener("click", () => showSettings(true));
  $("clockNav").addEventListener("click", () => showSettings(false));
  $("backBtn").addEventListener("click", () => showSettings(false));
  $("startBtn").addEventListener("click", () => {
    if (timer.running()) timer.pause(); else timer.start();
    renderClock();
  });
  $("lapBtn").addEventListener("click", () => {
    if (timer.running()) timer.lap(); else timer.reset();
    renderClock();
  });
  $("checkUpdatesBtn").addEventListener("click", () => updater.checkUpdates(false));
  $("updateBtn").addEventListener("click", () => updater.updateApp());
  $("diagnosticBtn").addEventListener("click", renderDiagnostics);
  // These resize listeners only update diagnostics, never the version.
  window.addEventListener("resize", () => { if (settingsOpen) renderDiagnostics(); });
  window.visualViewport?.addEventListener("resize", () => { if (settingsOpen) renderDiagnostics(); });
  renderClock();
  updateVersionUI(updater.snapshot());
  // Exactly one automatic check for each real execution of the page.
  updater.checkUpdates(true);
}
init();
