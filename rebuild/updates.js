// Independent update controller. It has no polling or lifecycle listeners.
export const validVersion = value =>
  typeof value === "string" && /^\d+\.\d+\.\d+$/.test(value) &&
  value.split(".").every(part => Number.isSafeInteger(Number(part)));

export function compareVersions(a, b) {
  if (!validVersion(a) || !validVersion(b)) throw new TypeError("Versão inválida");
  const left = a.split(".").map(Number), right = b.split(".").map(Number);
  for (let i = 0; i < 3; i++) {
    if (left[i] !== right[i]) return left[i] > right[i] ? 1 : -1;
  }
  return 0;
}

export function createUpdater({
  version, fetchImpl = globalThis.fetch.bind(globalThis),
  getHref = () => location.href, replace = url => location.replace(url),
  now = Date.now, onChange = () => {}, timeoutMs = 6000
}) {
  if (!validVersion(version)) throw new TypeError("Versão local inválida");
  let remoteVersion = null, status = "idle", checking = false, reloading = false;

  const available = () => remoteVersion !== null && compareVersions(remoteVersion, version) > 0;
  const snapshot = () => ({version, remoteVersion, status, checking, reloading, available: available()});
  const publish = () => onChange(snapshot());

  function updateApp() {
    if (checking || reloading || !available()) return false;
    reloading = true;
    publish();
    const url = new URL("./", getHref());
    url.searchParams.set("v", remoteVersion);
    url.searchParams.set("t", String(now()));
    replace(url.href);
    return true;
  }

  async function checkUpdates(autoApply = false) {
    if (checking || reloading) return snapshot();
    checking = true;
    status = "checking";
    publish();
    const controller = typeof AbortController === "function" ? new AbortController() : null;
    const timeout = controller ? setTimeout(() => controller.abort(), timeoutMs) : null;
    try {
      const url = new URL("./version.json", getHref());
      url.searchParams.set("check", String(now()));
      const response = await fetchImpl(url.href, {
        cache: "no-store",
        ...(controller ? {signal: controller.signal} : {})
      });
      if (!response.ok) throw new Error("HTTP " + response.status);
      const data = await response.json();
      if (!data || !validVersion(data.version)) throw new Error("Versão inválida");
      remoteVersion = data.version;
      status = available() ? "available" : "current";
    } catch (_) {
      remoteVersion = null;
      status = "error";
    } finally {
      if (timeout !== null) clearTimeout(timeout);
      checking = false;
      publish();
    }
    // A stale HTML response with an already-requested version must never loop.
    if (autoApply && available() &&
        new URL(getHref()).searchParams.get("v") !== remoteVersion) {
      updateApp();
    }
    return snapshot();
  }

  return {checkUpdates, updateApp, snapshot};
}
