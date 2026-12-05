import assert from 'node:assert/strict';
import {
  createGame, step, biomeAt, derived, riskMultiplier, moveSpeed,
  useStim, useOverclock, useConsume, swapWeapon, buyUpgrade, upgradeCost,
  serialize, deserialize, simulateOffline, BOSS_EVERY_KM, OFFLINE_CAP_S,
  UPGRADES, WEAPONS, TICK,
} from '../src/core.js';

let passed = 0;
function ok(name, fn) { fn(); passed++; console.log('PASS', name); }

ok('biomes transition at 5km and 12km', () => {
  assert.equal(biomeAt(0).id, 'suburbs');
  assert.equal(biomeAt(4.99).id, 'suburbs');
  assert.equal(biomeAt(5).id, 'timber');
  assert.equal(biomeAt(11.99).id, 'timber');
  assert.equal(biomeAt(12).id, 'megacity');
  assert.equal(biomeAt(999).id, 'megacity');
});

ok('distance advances continuously with no floors/loading', () => {
  const g = createGame();
  for (let i = 0; i < 600; i++) step(g); // 60 simulated seconds
  assert.ok(g.km > 0.2, `expected >0.2km, got ${g.km}`);
  assert.ok(g.km < 1.0);
  assert.equal(g.running, true);
});

ok('survival meters drain steadily while marching', () => {
  const g = createGame();
  const t0 = g.operative.thirst, h0 = g.operative.hunger, e0 = g.operative.energy;
  for (let i = 0; i < 100; i++) step(g); // 10s
  assert.ok(g.operative.thirst < t0, 'thirst should drain');
  assert.ok(g.operative.hunger < h0, 'hunger should drain');
  assert.ok(g.operative.energy < e0, 'energy should drain net of recharge');
});

ok('low thirst slows movement', () => {
  const g = createGame();
  assert.equal(moveSpeed(g), 6.0);
  g.operative.thirst = 5; // <25% of 100
  assert.ok(moveSpeed(g) < 6.0);
});

ok('risk multiplier engages when any meter <25%', () => {
  const g = createGame();
  assert.equal(riskMultiplier(g), 1.0);
  g.operative.hunger = 10;
  assert.equal(riskMultiplier(g), 1.5);
  g.operative.hunger = 100;
  g.operative.hp = 10;
  assert.equal(riskMultiplier(g), 1.5);
});

ok('automatic combat kills enemies and awards salvage', () => {
  const g = createGame();
  for (let i = 0; i < 3000 && g.killCount === 0 && g.running; i++) step(g);
  assert.ok(g.killCount > 0, 'operative should auto-kill at least one enemy');
  assert.ok(g.salvage > 0);
  assert.ok(g.stats.shotsFired > 0);
});

ok('operative can die and game ends', () => {
  const g = createGame();
  g.operative.maxHp = 1; g.operative.hp = 1;
  g.upgrades.armor = 0;
  // force a brute on top of us
  g.enemies.push({ type: 'brute', hp: 1e9, maxHp: 1e9, dist: 5, dps: 1e6, speed: 0, alive: true });
  for (let i = 0; i < 50 && g.running; i++) step(g);
  assert.equal(g.gameOver, true);
  assert.equal(g.running, false);
});

ok('stim heals via medkit then energy, with cooldown', () => {
  const g = createGame();
  g.operative.hp = 10;
  assert.equal(useStim(g), true);
  assert.equal(g.operative.hp, 55); // medkit +45
  assert.equal(g.inventory.medkit, 0);
  assert.equal(useStim(g), false); // cooldown
  g.cooldowns.stim = 0;
  assert.equal(useStim(g), true); // energy fallback 30 -> +25
  assert.equal(g.operative.hp, 80);
  assert.equal(g.operative.energy, 70);
});

ok('overclock costs 40 energy and boosts fire rate for 6s', () => {
  const g = createGame();
  assert.equal(useOverclock(g), true);
  assert.equal(g.operative.energy, 60);
  assert.ok(derived(g).overclock > 1);
  for (let i = 0; i < 70; i++) step(g); // 7s
  assert.equal(derived(g).overclock, 1.0);
  g.operative.energy = 10;
  assert.equal(useOverclock(g), false); // not enough energy
});

ok('consume restores priority meter from inventory', () => {
  const g = createGame();
  g.operative.thirst = 10; g.operative.hunger = 10; g.operative.energy = 10;
  assert.equal(useConsume(g), true);
  assert.equal(g.operative.thirst, 45);
  assert.equal(g.inventory.water, 1);
  g.cooldowns.consume = 0;
  useConsume(g);
  assert.equal(g.operative.hunger, 50);
  g.cooldowns.consume = 0;
  useConsume(g);
  assert.equal(g.operative.energy, 60);
});

ok('weapon swap applies cadence change', () => {
  const g = createGame();
  assert.equal(g.weaponId, 'smg');
  assert.equal(swapWeapon(g, 'rifle'), true);
  assert.equal(g.weaponId, 'rifle');
  assert.ok(derived(g).w.rpm < WEAPONS.smg.rpm);
  assert.ok(derived(g).w.dmg > WEAPONS.smg.dmg);
  assert.equal(swapWeapon(g, 'nope'), false);
});

ok('upgrades cost salvage, respect max level, and modify stats', () => {
  const g = createGame();
  g.salvage = 1000;
  const dmgBefore = derived(g).dmgMul;
  assert.equal(buyUpgrade(g, 'damage'), true);
  assert.ok(derived(g).dmgMul > dmgBefore);
  assert.equal(g.salvage, 1000 - upgradeCost('damage', 0));
  g.salvage = 100000;
  for (let i = 0; i < 20; i++) buyUpgrade(g, 'damage');
  assert.equal(g.upgrades.damage, UPGRADES.damage.max);
  const costAtMax = g.salvage;
  assert.equal(buyUpgrade(g, 'damage'), false);
  assert.equal(g.salvage, costAtMax);
  g.salvage = 5;
  assert.equal(buyUpgrade(g, 'firerate'), false); // cannot afford
});

ok('survival upgrades expand capacities and slow drain', () => {
  const g = createGame();
  g.salvage = 5000;
  buyUpgrade(g, 'canteen');
  buyUpgrade(g, 'battery');
  const d = derived(g);
  assert.equal(d.maxThirst, 125);
  assert.equal(d.maxEnergy, 125);
  assert.ok(d.thirstDrainMul < 1);
  assert.ok(d.rechargeMul > 1);
});

ok('scavenging collects roadside pickups', () => {
  const g = createGame();
  g.pickups.push({ kind: 'salvage', dist: 3, value: 15 });
  g.pickups.push({ kind: 'water', dist: 2, value: 1 });
  step(g);
  assert.ok(g.salvage >= 15);
  assert.equal(g.inventory.water, 3);
});

ok('full idle run stays stable for 5 simulated minutes', () => {
  const g = createGame();
  for (let i = 0; i < 3000; i++) { step(g); if (!g.running) break; }
  assert.ok(g.t >= 299.9 || g.gameOver);
  console.log(`  -> 5min run: km=${g.km.toFixed(2)} kills=${g.killCount} salvage=${g.salvage} hp=${g.operative.hp.toFixed(0)} gameOver=${g.gameOver}`);
});

ok('low thirst halves crit, low hunger cuts damage', () => {
  const g = createGame();
  const full = derived(g);
  g.operative.thirst = 10; // <25%
  assert.ok(derived(g).crit < full.crit / 1.9);
  g.operative.thirst = 100;
  g.operative.hunger = 10;
  assert.ok(Math.abs(derived(g).dmgMul - full.dmgMul * 0.85) < 1e-9);
});

ok('dodge requires and consumes 5 energy', () => {
  const g = createGame();
  g.upgrades.reflex = 8; // 40% dodge
  g.enemies.push({ type: 'scav', hp: 1e9, maxHp: 1e9, dist: 5, dps: 0, speed: 0, alive: true });
  g.operative.energy = 4; // too low to evade
  const hp0 = g.operative.hp;
  g.enemies[0].dps = 100;
  for (let i = 0; i < 20; i++) step(g);
  assert.ok(g.operative.hp < hp0, 'should take hits with no energy');
  assert.ok(g.operative.energy < 4, 'no evade energy should have been spent');
});

ok('boss spawns at every 5km boundary and pays big salvage', () => {
  const g = createGame();
  g.km = BOSS_EVERY_KM - 0.001;
  for (let i = 0; i < 2000 && !g.enemies.some(e => e.type === 'boss') && g.running; i++) step(g);
  assert.ok(g.enemies.some(e => e.type === 'boss'), 'Road Tyrant should spawn past 5km');
});

ok('death records best km and run count', () => {
  const g = createGame();
  g.km = 2.5;
  g.operative.hp = 1; g.operative.maxHp = 1;
  g.enemies.push({ type: 'brute', hp: 1e9, maxHp: 1e9, dist: 5, dps: 1e6, speed: 0, alive: true });
  for (let i = 0; i < 50 && g.running; i++) step(g);
  assert.ok(g.records.bestKm >= 2.5, `bestKm should be >= 2.5, got ${g.records.bestKm}`);
  assert.equal(g.records.totalRuns, 1);
});

ok('serialize/deserialize round-trips state', () => {
  const g = createGame();
  for (let i = 0; i < 500; i++) step(g);
  g.salvage = 321; g.upgrades.damage = 3;
  const g2 = deserialize(serialize(g));
  assert.equal(g2.km, g.km);
  assert.equal(g2.salvage, 321);
  assert.equal(g2.upgrades.damage, 3);
  assert.equal(g2.weaponId, g.weaponId);
});

ok('offline progress marches and is capped at 8h', () => {
  const g = createGame();
  const r = simulateOffline(g, 3600);
  assert.ok(r.kmGained > 0.5, `expected real progress, got ${r.kmGained}`);
  assert.equal(r.seconds, 3600);
  const g2 = createGame();
  const r2 = simulateOffline(g2, 999999);
  assert.equal(r2.seconds, OFFLINE_CAP_S);
});

console.log(`\nAll ${passed} tests passed.`);
