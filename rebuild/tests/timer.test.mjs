import {test} from "node:test";
import assert from "node:assert/strict";
import {createTimer, formatTime, normalizeState} from "../timer.js";

test("cronômetro inicia, pausa, continua, registra voltas e zera", () => {
  let time = 1000;
  const saved = [];
  const timer = createTimer(null, {now: () => time, onSave: state => saved.push(state)});
  assert.equal(timer.running(), false);
  assert.equal(timer.start(), true);
  time += 1200;
  assert.equal(timer.elapsed(), 1200);
  assert.equal(timer.lap(), true);
  time += 800;
  assert.equal(timer.lap(), true);
  assert.deepEqual(timer.snapshot().laps, [1200,800]);
  assert.equal(timer.reset(), false);
  assert.equal(timer.pause(), true);
  time += 5000;
  assert.equal(timer.elapsed(), 2000);
  timer.start();
  time += 333;
  timer.pause();
  assert.equal(timer.elapsed(), 2333);
  timer.reset();
  assert.deepEqual(timer.snapshot(), {elapsed:0,startedAt:null,laps:[]});
  assert.equal(saved.length, 7);
});

test("preserva estado serializado durante atualização inclusive se estava rodando", () => {
  let time = 1000, stored;
  const timer = createTimer(null, {now: () => time, onSave: state => {stored = JSON.stringify(state);}});
  timer.start();
  time = 2460;
  timer.lap();
  time = 3000;
  const restored = createTimer(JSON.parse(stored), {now: () => time});
  assert.equal(restored.running(), true);
  assert.equal(restored.elapsed(), 2000);
  assert.deepEqual(restored.snapshot().laps,[1460]);
});

test("normaliza dados inválidos sem apagar outras chaves", () => {
  assert.deepEqual(normalizeState({elapsed:-5,startedAt:"err",laps:[25,-3,null]}),{elapsed:0,startedAt:null,laps:[25]});
  assert.deepEqual(normalizeState(null),{elapsed:0,startedAt:null,laps:[]});
});

test("formata centésimos, minutos e tempos longos", () => {
  assert.equal(formatTime(0).full,"00:00,00");
  assert.equal(formatTime(1234).full,"00:01,23");
  assert.equal(formatTime(60555).full,"01:00,55");
  assert.equal(formatTime(7200123).full,"120:00,12");
});

test("três estados: pronto não tem volta, contando e parado exibem a volta atual", () => {
  let time = 1000;
  const timer = createTimer(null, {now: () => time});
  assert.deepEqual(timer.lapRows(), []);
  assert.equal(timer.currentLap(), null);
  timer.start();
  assert.deepEqual(timer.lapRows(), [{number:1,duration:0,current:true}]);
  time += 4050;
  assert.equal(formatTime(timer.currentLap()).full, "00:04,05");
  timer.pause();
  time += 2000;
  assert.deepEqual(timer.lapRows(), [{number:1,duration:4050,current:true}]);
  timer.start();
  time += 100;
  timer.lap();
  time += 200;
  assert.deepEqual(timer.lapRows(), [
    {number:2,duration:200,current:true},
    {number:1,duration:4150,current:false}
  ]);
  timer.pause();
  timer.reset();
  assert.deepEqual(timer.lapRows(), []);
});
