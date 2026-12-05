// MileZero — pure simulation core (no DOM). Usable in Node and browser.

export const TICK = 0.1; // seconds per simulation tick
export const BASE_SPEED = 6.0; // m/s forward march

export const BIOMES = [
  { id: 'suburbs', name: 'OVERGROWN SUBURBS', from: 0, to: 5, tint: '#3d5a3a', enemyMul: 1.0, ambush: 0.10, salvageMul: 1.0 },
  { id: 'timber', name: 'DENSE TIMBER', from: 5, to: 12, tint: '#2c4a33', enemyMul: 1.35, ambush: 0.22, salvageMul: 1.15 },
  { id: 'megacity', name: 'RUINED MEGACITY', from: 12, to: Infinity, tint: '#3a3a44', enemyMul: 1.8, ambush: 0.30, salvageMul: 1.35 },
];

export const WEAPONS = {
  smg: { id: 'smg', name: 'SUBMACHINE GUN', dmg: 9, rpm: 650, range: 260, pellets: 1, crit: 0.08, noise: 1.0, swapTime: 1.2 },
  rifle: { id: 'rifle', name: 'HUNTING RIFLE', dmg: 55, rpm: 45, range: 620, pellets: 1, crit: 0.25, noise: 0.6, swapTime: 1.8 },
  suppressed: { id: 'suppressed', name: 'SUPPRESSED CARBINE', dmg: 22, rpm: 300, range: 380, pellets: 1, crit: 0.15, noise: 0.15, swapTime: 1.5 },
};

export const ENEMY_TYPES = {
  scav: { name: 'Road Scav', hp: 40, dps: 3.0, speed: 3.2, salvage: [6, 12] },
  raider: { name: 'Raider Patrol', hp: 90, dps: 6.5, speed: 4.0, salvage: [12, 22] },
  brute: { name: 'Armored Brute', hp: 260, dps: 12.0, speed: 2.2, salvage: [30, 55] },
  boss: { name: 'ROAD TYRANT', hp: 1500, dps: 18.0, speed: 1.5, salvage: [150, 250], boss: true },
};

export const CONSUMABLES = {
  water: { name: 'CANTEEN WATER', thirst: 35 },
  ration: { name: 'FIELD RATION', hunger: 40 },
  cell: { name: 'POWER CELL', energy: 50 },
  medkit: { name: 'MED-INJECT', hp: 45 },
};

// Upgrade tables: cost grows geometrically, effect is per-level.
export const UPGRADES = {
  // Operative & gear
  damage: { tree: 'operative', name: 'WEAPON CALIBER', max: 10, baseCost: 40, costMul: 1.6, desc: '+12% weapon damage / lvl' },
  firerate: { tree: 'operative', name: 'TRIGGER ASSEMBLY', max: 8, baseCost: 50, costMul: 1.65, desc: '+8% fire rate / lvl' },
  reload: { tree: 'operative', name: 'MAG FEED', max: 6, baseCost: 45, costMul: 1.6, desc: '-10% reload time / lvl' },
  optics: { tree: 'operative', name: 'OPTICS', max: 6, baseCost: 60, costMul: 1.7, desc: '+4% crit & +8% range / lvl' },
  suppressor: { tree: 'operative', name: 'SUPPRESSOR', max: 3, baseCost: 80, costMul: 1.9, desc: '-25% ambush pull chance / lvl' },
  armor: { tree: 'operative', name: 'ARMOR PLATING', max: 8, baseCost: 55, costMul: 1.65, desc: '-8% damage taken / lvl' },
  reflex: { tree: 'operative', name: 'REFLEX IMPLANT', max: 8, baseCost: 55, costMul: 1.65, desc: '+5% dodge chance / lvl' },
  magnet: { tree: 'operative', name: 'LOOT MAGNET', max: 6, baseCost: 40, costMul: 1.6, desc: '+30% scavenge radius / lvl' },
  // Survival & logistics
  canteen: { tree: 'survival', name: 'CANTEEN / FILTER', max: 8, baseCost: 35, costMul: 1.55, desc: '+25 max thirst, -8% thirst drain / lvl' },
  rationpack: { tree: 'survival', name: 'RATION PACK', max: 8, baseCost: 35, costMul: 1.55, desc: '+25 max hunger, -8% hunger drain / lvl' },
  battery: { tree: 'survival', name: 'POWER CELL BANK', max: 8, baseCost: 45, costMul: 1.6, desc: '+25 max energy, +12% recharge / lvl' },
  generator: { tree: 'survival', name: 'FIELD GENERATOR', max: 6, baseCost: 70, costMul: 1.75, desc: '+0.06 energy/s passive / lvl' },
};

export function biomeAt(km) {
  return BIOMES.find(b => km >= b.from && km < b.to);
}

export const BOSS_EVERY_KM = 5;
export const OFFLINE_CAP_S = 8 * 3600; // idle progress capped at 8h

export function createGame() {
  return {
    records: { bestKm: 0, totalRuns: 0 },
    lastBossTier: 0,
    t: 0, // seconds elapsed
    km: 0,
    running: true,
    gameOver: false,
    operative: {
      hp: 100, maxHp: 100,
      thirst: 100, maxThirst: 100,
      hunger: 100, maxHunger: 100,
      energy: 100, maxEnergy: 100,
    },
    weaponId: 'smg',
    inventory: { water: 2, ration: 2, cell: 1, medkit: 1 },
    salvage: 0,
    upgrades: {}, // id -> level
    enemies: [], // {type, hp, maxHp, dist, dps, speed, alive}
    pickups: [], // {kind, dist, value}
    spawnCursor: 120, // meters ahead where next spawn is scheduled
    killCount: 0,
    log: [],
    cooldowns: { stim: 0, overclock: 0, consume: 0 },
    overclockUntil: 0,
    weaponSwapUntil: 0,
    stats: { shotsFired: 0, kills: 0, damageDealt: 0, damageTaken: 0, scavenged: 0 },
  };
}

// ---- derived stats ----
export function upLevel(g, id) { return g.upgrades[id] || 0; }

export function derived(g) {
  const L = id => upLevel(g, id);
  const w = WEAPONS[g.weaponId];
  const maxThirst = 100 + 25 * L('canteen');
  const maxHunger = 100 + 25 * L('rationpack');
  const maxEnergy = 100 + 25 * L('battery');
  const o = g.operative;
  // low hydration destabilizes aim (crit halved); low rations weaken recoil control (dmg -15%)
  const thirstRatio = maxThirst > 0 ? o.thirst / maxThirst : 1;
  const hungerRatio = maxHunger > 0 ? o.hunger / maxHunger : 1;
  const dmgMul = (1 + 0.12 * L('damage')) * (hungerRatio < 0.25 ? 0.85 : 1);
  const rpmMul = 1 + 0.08 * L('firerate');
  const reloadMul = Math.max(0.4, 1 - 0.10 * L('reload'));
  const crit = (w.crit + 0.04 * L('optics')) * (thirstRatio < 0.25 ? 0.5 : 1);
  const range = w.range * (1 + 0.08 * L('optics'));
  const noise = w.noise * Math.pow(0.75, L('suppressor'));
  const armorMul = Math.max(0.2, 1 - 0.08 * L('armor'));
  const dodge = Math.min(0.6, 0.05 * L('reflex'));
  const magnetMul = 1 + 0.30 * L('magnet');
  const thirstDrainMul = Math.pow(0.92, L('canteen'));
  const hungerDrainMul = Math.pow(0.92, L('rationpack'));
  const rechargeMul = 1 + 0.12 * L('battery');
  const passiveEnergy = 0.06 * L('generator');
  const overclock = g.t < g.overclockUntil ? 2.5 : 1.0;
  return { w, dmgMul, rpmMul, reloadMul, crit, range, noise, armorMul, dodge, magnetMul,
    maxThirst, maxHunger, maxEnergy, thirstDrainMul, hungerDrainMul, rechargeMul, passiveEnergy, overclock };
}

// Risk-reward: any meter below 25% boosts salvage.
export function riskMultiplier(g) {
  const o = g.operative;
  const low = o.thirst / o.maxThirst < 0.25 || o.hunger / o.maxHunger < 0.25 || o.energy / o.maxEnergy < 0.25 || o.hp / o.maxHp < 0.25;
  return low ? 1.5 : 1.0;
}

// ---- meter drain (per second while marching) ----
const THIRST_DRAIN = 0.12; // per s
const HUNGER_DRAIN = 0.08; // per s
const ENERGY_DRAIN = 0.10; // per s

export function drainMeters(g, dt) {
  const d = derived(g);
  const o = g.operative;
  o.thirst = clamp(o.thirst - THIRST_DRAIN * d.thirstDrainMul * dt, 0, d.maxThirst);
  o.hunger = clamp(o.hunger - HUNGER_DRAIN * d.hungerDrainMul * dt, 0, d.maxHunger);
  o.energy = clamp(o.energy - ENERGY_DRAIN * dt, 0, d.maxEnergy);
  o.energy = clamp(o.energy + d.passiveEnergy * d.rechargeMul * dt, 0, d.maxEnergy);
  // low hydration slows the march and steadies aim
  return d;
}

export function moveSpeed(g) {
  const o = g.operative;
  let s = BASE_SPEED;
  if (o.thirst / o.maxThirst < 0.25) s *= 0.75; // dehydrated slows movement
  if (o.hunger / o.maxHunger < 0.25) s *= 0.9;
  return s;
}

// ---- spawning ----
function pickEnemyType(g) {
  const b = biomeAt(g.km);
  const roll = Math.random();
  if (b.id === 'suburbs') return roll < 0.8 ? 'scav' : 'raider';
  if (b.id === 'timber') return roll < 0.5 ? 'scav' : roll < 0.9 ? 'raider' : 'brute';
  return roll < 0.35 ? 'raider' : roll < 0.8 ? 'brute' : 'scav';
}

export function spawnAhead(g) {
  const d = derived(g);
  const b = biomeAt(g.km);
  const type = pickEnemyType(g);
  const base = ENEMY_TYPES[type];
  const hp = base.hp * b.enemyMul * (1 + g.km * 0.04);
  // noise pulls extra ambush enemies
  const ambushChance = b.ambush * (1 - 0.25 * upLevel(g, 'suppressor')) * d.noise;
  const dist = g.spawnCursor + 40 + Math.random() * 120;
  g.enemies.push({ type, hp, maxHp: hp, dist, dps: base.dps * b.enemyMul, speed: base.speed, alive: true });
  // boss every BOSS_EVERY_KM km: the Road Tyrant blocks the road
  const bossTier = Math.floor(g.km / BOSS_EVERY_KM);
  if (bossTier > (g.lastBossTier || 0)) {
    g.lastBossTier = bossTier;
    const bhp = ENEMY_TYPES.boss.hp * b.enemyMul * (1 + g.km * 0.04);
    g.enemies.push({ type: 'boss', hp: bhp, maxHp: bhp, dist: dist + 200, dps: ENEMY_TYPES.boss.dps * b.enemyMul, speed: ENEMY_TYPES.boss.speed, alive: true });
    g.log.push('!! ROAD TYRANT blocks the road !!');
  }
  if (Math.random() < ambushChance * 0.5) {
    g.enemies.push({ type: 'raider', hp: 90 * b.enemyMul, maxHp: 90 * b.enemyMul, dist: dist + 15 + Math.random() * 40, dps: 6.5, speed: 4.0, alive: true });
  }
  g.spawnCursor = dist + 60 + Math.random() * 140;
}

export function spawnPickup(g) {
  const d = derived(g);
  const roll = Math.random();
  let kind, value = 1;
  if (roll < 0.34) kind = 'salvage';
  else if (roll < 0.58) kind = 'water';
  else if (roll < 0.80) kind = 'ration';
  else if (roll < 0.92) kind = 'cell';
  else kind = 'medkit';
  if (kind === 'salvage') value = 4 + Math.floor(Math.random() * 10);
  g.pickups.push({ kind, dist: g.spawnCursor + 30 + Math.random() * 90, value });
}

// ---- combat ----
export function combatTick(g, dt) {
  const d = derived(g);
  const speed = moveSpeed(g);
  // enemies close distance relative to road
  for (const e of g.enemies) {
    if (!e.alive) continue;
    e.dist -= (speed - e.speed) * dt;
  }
  // auto-fire at nearest enemy in range
  const target = g.enemies.filter(e => e.alive && e.dist <= d.range && e.dist > -40).sort((a, b) => a.dist - b.dist)[0];
  g._fireAcc = (g._fireAcc || 0) + dt * (d.w.rpm / 60) * d.rpmMul * d.overclock;
  while (g._fireAcc >= 1 && target) {
    g._fireAcc -= 1;
    g.stats.shotsFired++;
    const crit = Math.random() < d.crit;
    let dmg = d.w.dmg * d.dmgMul * (crit ? 2 : 1);
    target.hp -= dmg;
    g.stats.damageDealt += dmg;
    if (target.hp <= 0 && target.alive) {
      target.alive = false;
      g.killCount++; g.stats.kills++;
      const t = ENEMY_TYPES[target.type];
      const sal = t.salvage[0] + Math.random() * (t.salvage[1] - t.salvage[0]);
      g.salvage += Math.round(sal * riskMultiplier(g) * biomeAt(g.km).salvageMul);
      g.log.push(`Downed ${t.name} +${Math.round(sal * riskMultiplier(g) * biomeAt(g.km).salvageMul)} salvage`);
    }
  }
  // enemies in melee range damage the operative
  for (const e of g.enemies) {
    if (!e.alive || e.dist > 8) continue;
    if (Math.random() < d.dodge && g.operative.energy >= 5) {
      g.operative.energy = Math.max(0, g.operative.energy - 5); // evade costs energy
      g.log.push('Dodged!');
      continue;
    }
    const dmg = e.dps * d.armorMul * dt;
    g.operative.hp -= dmg;
    g.stats.damageTaken += dmg;
  }
  // reap enemies that charged past
  g.enemies = g.enemies.filter(e => e.alive && e.dist > -60);
  if (g.operative.hp <= 0) {
    g.operative.hp = 0;
    g.gameOver = true;
    g.running = false;
    g.records.bestKm = Math.max(g.records.bestKm || 0, g.km);
    g.records.totalRuns = (g.records.totalRuns || 0) + 1;
  }
}

// ---- persistence (Android save games / web localStorage) ----
export function serialize(g) { return JSON.stringify(g); }

export function deserialize(json) {
  const g = createGame();
  const data = JSON.parse(json);
  for (const k of Object.keys(g)) if (k in data) g[k] = data[k];
  return g;
}

// ---- idle/offline progress: march continues while away, capped ----
export function simulateOffline(g, seconds) {
  const n = Math.min(Math.floor(seconds), OFFLINE_CAP_S);
  const km0 = g.km, sal0 = g.salvage, k0 = g.killCount;
  for (let i = 0; i < n && g.running; i++) step(g, 1.0);
  return { seconds: n, kmGained: g.km - km0, salvageGained: g.salvage - sal0, kills: g.killCount - k0, gameOver: g.gameOver };
}

// ---- pickups / scavenge ----
export function scavengeTick(g, dt) {
  const d = derived(g);
  const speed = moveSpeed(g);
  const radius = 6 * d.magnetMul; // meters pickup radius
  for (const p of g.pickups) p.dist -= speed * dt;
  const got = g.pickups.filter(p => p.dist <= radius && p.dist > -10);
  g.pickups = g.pickups.filter(p => !(p.dist <= radius && p.dist > -10));
  for (const p of got) {
    g.stats.scavenged++;
    if (p.kind === 'salvage') g.salvage += p.value;
    else g.inventory[p.kind] = (g.inventory[p.kind] || 0) + 1;
    g.log.push(`Scavenged ${p.kind === 'salvage' ? p.value + ' salvage' : p.kind}`);
  }
}

// ---- tactical abilities ----
export function useStim(g) {
  if (g.cooldowns.stim > 0 || g.gameOver) return false;
  const o = g.operative;
  if (g.inventory.medkit > 0) {
    g.inventory.medkit--;
    o.hp = clamp(o.hp + CONSUMABLES.medkit.hp, 0, o.maxHp);
  } else if (o.energy >= 30) {
    o.energy -= 30;
    o.hp = clamp(o.hp + 25, 0, o.maxHp);
  } else return false;
  g.cooldowns.stim = 8;
  g.log.push('Med-inject administered');
  return true;
}

export function useOverclock(g) {
  if (g.cooldowns.overclock > 0 || g.gameOver) return false;
  if (g.operative.energy < 40) return false;
  g.operative.energy -= 40;
  g.overclockUntil = g.t + 6;
  g.cooldowns.overclock = 20;
  g.log.push('OVERCLOCK ENGAGED');
  return true;
}

export function useConsume(g) {
  if (g.cooldowns.consume > 0 || g.gameOver) return false;
  const o = g.operative, inv = g.inventory;
  const d = derived(g);
  // consume whichever meter is most depleted and has stock
  const options = [
    { kind: 'water', ratio: o.thirst / d.maxThirst, add: CONSUMABLES.water.thirst, max: d.maxThirst, cur: () => o.thirst, set: v => o.thirst = v },
    { kind: 'ration', ratio: o.hunger / d.maxHunger, add: CONSUMABLES.ration.hunger, max: d.maxHunger, cur: () => o.hunger, set: v => o.hunger = v },
    { kind: 'cell', ratio: o.energy / d.maxEnergy, add: CONSUMABLES.cell.energy, max: d.maxEnergy, cur: () => o.energy, set: v => o.energy = v },
  ].filter(o2 => inv[o2.kind] > 0 && o2.cur() < o2.max - 1);
  if (!options.length) return false;
  options.sort((a, b) => a.ratio - b.ratio);
  const pick = options[0];
  inv[pick.kind]--;
  pick.set(clamp(pick.cur() + pick.add, 0, pick.max));
  g.cooldowns.consume = 2;
  return true;
}

export function swapWeapon(g, id) {
  if (!WEAPONS[id] || id === g.weaponId || g.gameOver) return false;
  g.weaponId = id;
  g.weaponSwapUntil = g.t + WEAPONS[id].swapTime;
  g.log.push(`Swapped to ${WEAPONS[id].name}`);
  return true;
}

export function buyUpgrade(g, id) {
  const u = UPGRADES[id];
  if (!u) return false;
  const lvl = upLevel(g, id);
  if (lvl >= u.max) return false;
  const cost = Math.round(u.baseCost * Math.pow(u.costMul, lvl));
  if (g.salvage < cost) return false;
  g.salvage -= cost;
  g.upgrades[id] = lvl + 1;
  g.log.push(`${u.name} -> lv${lvl + 1}`);
  return true;
}

export function upgradeCost(id, lvl) {
  const u = UPGRADES[id];
  return Math.round(u.baseCost * Math.pow(u.costMul, lvl));
}

// ---- main step ----
export function step(g, dt = TICK) {
  if (!g.running) return g;
  g.t += dt;
  for (const k in g.cooldowns) g.cooldowns[k] = Math.max(0, g.cooldowns[k] - dt);
  drainMeters(g, dt);
  const speed = moveSpeed(g);
  g.km += (speed * dt) / 1000;
  // keep road populated
  while (g.spawnCursor < g.km * 1000 + 900) {
    spawnAhead(g);
    if (Math.random() < 0.7) spawnPickup(g);
  }
  combatTick(g, dt);
  scavengeTick(g, dt);
  if (g.log.length > 30) g.log = g.log.slice(-30);
  return g;
}

export function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
