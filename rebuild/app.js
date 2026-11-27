import {createUpdater} from "./updates.js?v=0.1.0";
import {createTimer, formatTime} from "./timer.js?v=0.1.0";

const VERSION = "0.1.0";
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

function paintTime() {
  const t = formatTime(timer.elapsed());
  $("timeMain").textContent = t.main;
  $("timeFraction").textContent = t.fraction;
}
function tick() {
  frame = 0;
  paintTime();
  if (timer.running() && !settingsOpen) frame = requestAnimationFrame(tick);
}
function renderClock() {
  cancelAnimationFrame(frame);
  frame = 0;
  paintTime();
  const running = timer.running();
  const elapsed = timer.elapsed();
  $("startBtn").textContent = running ? "Pausar" : elapsed > 0 ? "Continuar" : "Iniciar";
  $("startBtn").classList.toggle("running", running);
  $("lapBtn").textContent = running ? "Volta" : "Zerar";
  $("lapBtn").disabled = !running && elapsed === 0 && timer.snapshot().laps.length === 0;
  $("timerStatus").textContent = running ? "Em andamento" : elapsed > 0 ? "Pausado" : "Pronto";
  const laps = timer.snapshot().laps;
  $("lapCount").textContent = String(laps.length);
  $("emptyLaps").hidden = laps.length !== 0;
  $("lapList").replaceChildren(...laps.map((duration, i) => {
    const li = document.createElement("li");
    const name = document.createElement("span"), value = document.createElement("span");
    name.textContent = "Volta " + (i + 1);
    value.textContent = formatTime(duration).full;
    li.append(name, value);
    return li;
  }).reverse());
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
  $("settingsBtn").hidden = open;
  $("settingsBtn").setAttribute("aria-expanded", String(open));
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
    $("settingsBtn").focus({preventScroll: true});
  }
}

function init() {
  $("settingsBtn").addEventListener("click", () => showSettings(true));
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
