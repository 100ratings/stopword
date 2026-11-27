import {test} from "node:test";
import assert from "node:assert/strict";
import {createUpdater, compareVersions, validVersion} from "../updates.js";

function setup({remote = "0.1.0", href = "https://example.test/stopword/rebuild/", error = null, responseOk = true, fetchImpl} = {}) {
  const requests = [], reloads = [], states = [];
  const updater = createUpdater({
    version: "0.1.0",
    getHref: () => href,
    now: () => 12345,
    replace: url => reloads.push(url),
    onChange: state => states.push(state),
    fetchImpl: fetchImpl || (async (url, options) => {
      requests.push({url, options});
      if (error) throw error;
      return {ok: responseOk, status: responseOk ? 200 : 503, json: async () => ({version: remote})};
    }),
  });
  return {updater, requests, reloads, states};
}

test("comparação semântica e validação", () => {
  assert.equal(compareVersions("1.10.0","1.9.9"), 1);
  assert.equal(compareVersions("1.0.0","1.0.1"), -1);
  assert.equal(compareVersions("0.1.0","0.1.0"), 0);
  for (const bad of ["latest", "1.0", "1.0.0-beta", null, "1.2.999999999999999999999999"]) assert.equal(validVersion(bad), false);
});

test("mesma versão: consulta única, sem cache e sem reload", async () => {
  const {updater, requests, reloads} = setup();
  await updater.checkUpdates(true);
  assert.equal(requests.length, 1);
  assert.equal(requests[0].options.cache, "no-store");
  assert.equal(requests[0].url, "https://example.test/stopword/rebuild/version.json?check=12345");
  assert.equal(updater.snapshot().status, "current");
  assert.equal(updater.snapshot().available, false);
  assert.deepEqual(reloads, []);
});

test("abertura real atualiza automaticamente uma vez no escopo da base", async () => {
  const {updater, reloads, requests} = setup({remote: "0.1.1"});
  await updater.checkUpdates(true);
  assert.deepEqual(reloads, ["https://example.test/stopword/rebuild/?v=0.1.1&t=12345"]);
  assert.equal(updater.updateApp(), false);
  await updater.checkUpdates(true);
  assert.equal(requests.length, 1);
  assert.equal(reloads.length, 1);
});

test("Verificar detecta versão sem atualizar; Atualizar faz o reload", async () => {
  const {updater, reloads} = setup({remote: "0.2.0"});
  await updater.checkUpdates(false);
  assert.equal(updater.snapshot().status, "available");
  assert.equal(updater.snapshot().available, true);
  assert.equal(reloads.length, 0);
  assert.equal(updater.updateApp(), true);
  assert.deepEqual(reloads, ["https://example.test/stopword/rebuild/?v=0.2.0&t=12345"]);
});

test("HTML antigo com v solicitado não entra em loop", async () => {
  const {updater, reloads} = setup({remote: "0.1.1", href: "https://example.test/stopword/rebuild/?v=0.1.1&t=5"});
  await updater.checkUpdates(true);
  assert.equal(updater.snapshot().available, true);
  assert.deepEqual(reloads, []);
  assert.equal(updater.updateApp(), true);
  assert.equal(reloads.length, 1);
});

test("não faz downgrade", async () => {
  const {updater, reloads} = setup({remote: "0.0.1"});
  await updater.checkUpdates(true);
  assert.equal(updater.snapshot().status, "current");
  assert.deepEqual(reloads, []);
});

test("versão inválida, HTTP inválido ou erro de rede não recarregam", async () => {
  for (const options of [{remote: "bad"}, {responseOk: false}, {error: new Error("offline")}]) {
    const {updater, reloads} = setup(options);
    await updater.checkUpdates(true);
    assert.equal(updater.snapshot().status, "error");
    assert.equal(updater.snapshot().available, false);
    assert.deepEqual(reloads, []);
  }
});

test("consultas simultâneas não repetem a requisição", async () => {
  let resolveFetch, requests = 0;
  const {updater} = setup({fetchImpl: () => {
    requests++;
    return new Promise(resolve => { resolveFetch = resolve; });
  }});
  const first = updater.checkUpdates(true);
  await updater.checkUpdates(false);
  assert.equal(requests, 1);
  resolveFetch({ok: true, json: async () => ({version: "0.1.0"})});
  await first;
  assert.equal(updater.snapshot().checking, false);
});

test("falha após consulta nova desabilita atualização antiga", async () => {
  let fail = false;
  const {updater, reloads} = setup({fetchImpl: async () => {
    if (fail) throw new Error("offline");
    return {ok: true, json: async () => ({version: "0.1.1"})};
  }});
  await updater.checkUpdates(false);
  assert.equal(updater.snapshot().available, true);
  fail = true;
  await updater.checkUpdates(false);
  assert.equal(updater.snapshot().available, false);
  assert.equal(updater.updateApp(), false);
  assert.deepEqual(reloads, []);
});
