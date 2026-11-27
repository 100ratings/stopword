// Stopwatch state is independent of its display and of the update mechanism.
const millis = value => Number.isFinite(value) && value >= 0;

export function normalizeState(raw) {
  const elapsed = millis(raw?.elapsed) ? raw.elapsed : 0;
  const startedAt = millis(raw?.startedAt) ? raw.startedAt : null;
  const laps = Array.isArray(raw?.laps) ? raw.laps.filter(millis) : [];
  return {elapsed, startedAt, laps};
}

export function createTimer(initial, {now = Date.now, onSave = () => {}} = {}) {
  const state = normalizeState(initial);
  let completedTime = state.laps.reduce((sum, duration) => sum + duration, 0);
  const running = () => state.startedAt !== null;
  const elapsed = () => state.elapsed + (running() ? Math.max(0, now() - state.startedAt) : 0);
  const snapshot = () => ({elapsed: state.elapsed, startedAt: state.startedAt, laps: [...state.laps]});
  const currentLap = (total = elapsed()) => running() || total > 0 || state.laps.length > 0
    ? Math.max(0, total - completedTime)
    : null;
  const lapRows = (total = elapsed()) => {
    const rows = state.laps.map((duration, i) => ({number: i + 1, duration, current: false})).reverse();
    const current = currentLap(total);
    if (current !== null) rows.unshift({number: state.laps.length + 1, duration: current, current: true});
    return rows;
  };
  const save = () => onSave(snapshot());

  function start() {
    if (running()) return false;
    state.startedAt = now();
    save();
    return true;
  }

  function pause() {
    if (!running()) return false;
    state.elapsed = elapsed();
    state.startedAt = null;
    save();
    return true;
  }

  function lap() {
    if (!running()) return false;
    const duration = currentLap();
    state.laps.push(duration);
    completedTime += duration;
    save();
    return true;
  }

  function reset() {
    if (running()) return false;
    state.elapsed = 0;
    state.laps = [];
    completedTime = 0;
    save();
    return true;
  }

  return {running, elapsed, currentLap, lapRows, snapshot, start, pause, lap, reset};
}

export function formatTime(value) {
  const ms = Math.max(0, Math.floor(value));
  const m = String(Math.floor(ms / 60000)).padStart(2, "0");
  const s = String(Math.floor(ms / 1000) % 60).padStart(2, "0");
  const cs = String(Math.floor(ms / 10) % 100).padStart(2, "0");
  return {main: m + ":" + s, fraction: "," + cs, full: m + ":" + s + "," + cs};
}
