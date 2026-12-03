/* ============ the 3D host's glue ============
   The original game's code runs as it was written. Its canvases are drawn by the 3D host instead, so the drawing
   helpers here are stand-ins that tell the host (HOST, installed natively) what changed. */
function art(){ return ''; }
function artPlate(n, cap){ return `<div class="scene"><canvas id="scv"></canvas><div class="cap">${cap}</div></div>`; }
function artImg(){ return null; }
function artCover(){}
function artWarm(){}
function artCssOnce(){}
function artViewOpen(){ return false; }
function inlineCard(cv, id, refuse){ HOST.card(id, !!refuse); }
function fitCanvas(){}
function shakeMap(){ HOST.shake(); }
function redFlash(){ HOST.flash('red'); }
function repaintBattle(){ HOST.retile(); }
function camStep(){}
function prerender(){}
function drawCardFlip(){}
function drawCard(){}
function toggleFull(){ HOST.full(); }
function isFull(){ return false; }
function fullBtn(){ return ''; }
function padPoll(){}
function ftrCount(){}
function offerInstall(){}
function openSettings(){ HOST.settings(); }
function showTitle(){ if (S) save(); view = 'title'; B = null; S = null; ['#sheet', '#chars', '#settings', '#cardfx', '#mg', '#modal'].forEach(q => { const e = $(q); if (e) e.hidden = true; }); $('#app').innerHTML = ''; HOST.title(); }
/* the prologue's first page: the summons (029, without its painting) */
function showIntro(){
  view = 'intro'; S.scene = 'intro'; save(); titleAnim = null; AUDIO.setScene('explore');
  toTop(); $('#app').innerHTML = `<header class="hud"><div><div class="loc">The Pale</div><div class="sub">Genabackis · three days after</div></div><div class="hudr">${hudButtons()}</div></header>
  <div class="narr">
    <p>Three days ago the Moon's Spawn drifted away from the Pale, leaving behind a city that had surrendered and an army that hadn't survived the surrender. What's left of the Second Army lies in pits on the hillside. The cadre of mages is down to a handful. Onearm's Host holds the ruins, counts its dead, and doesn't talk about whose sorcery fell on whom.</p>
    <p>You are Sergeant ${esc(S.name)}, Fourth Squad, Seventh Company marines. Your squad came through the siege with all five of you still breathing, which in this army makes you either lucky or suspicious.</p>
    <p>This morning a runner found you with a message from the cadre. It said: <em>my tent, now.</em></p>
  </div>
  <div class="row"><button class="btn primary" id="bGo">Answer the summons</button><button class="btn" id="bSq">Meet the squad</button></div>`;
  G.sceneKind = 'camp';
  $('#bGo').onclick = () => { AUDIO.play('click'); $('#bGo').disabled = true; talk('intro_tat'); };
  $('#bSq').onclick = () => { AUDIO.play('click'); openChars(0); };
  bindHud();
}
let titleAnim = null;

/* ---- what the host calls ---- */
function __boot(){
  try { applySet(); } catch(e) { console.warn('applySet', e); }
  [CH1, CH2, CH3, CH4, CH5, CH6, CH7].forEach((c, i) => registerChapter(i + 1, c));
}
function __newGame(name, diff){ S = newState(name || 'Hask'); S.diff = diff || 'soldier'; save(); showIntro(); }
function __load(s){ S = s; resume(); }
function __view(){ return typeof view === 'undefined' ? '' : view; }
/* the area as the 3D map needs it: its tiles and who stands where right now */
function __area(){
  const a = AREA(), [kick, ttl] = splitTitle(a.title || '');
  const npcs = (a.npcs || []).map((n, i) => { let show = true, fresh = false; try { show = !n.show || !!n.show(); } catch(e) {} try { fresh = show && !!(n.fresh && n.fresh()); } catch(e) {}
    return {i, id:n.id, name:n.name, kind:n.kind, x:n.x, y:n.y, show, fresh, still:!!n.still}; });
  let folk = []; try { folk = (a.folk || []).map((f, i) => ({i, kind:f.kind, name:f.name || '', x:f.x, y:f.y})); } catch(e) {}
  let ways = []; try { ways = waysOf().map(w => ({c:w.c, node:w.node, x:w.at.x, y:w.at.y, tiles:w.tiles, exit:w.exit, label:w.label, lead:!!w.lead})); } catch(e) {}
  return {id:a.id || S.area, map:a.map, walk:a.walk, decor:a.decor || '', sub:(typeof a.sub === 'string' ? a.sub : ''), triggers:a.triggers || {}, start:a.start, kick, title:ttl, npcs, folk, ways, dark:!!a.dark};
}
function __pass(x, y){ return palePass(x, y); }
function __talkNpc(i){ const n = AREA().npcs[i]; if (!n || walking || !$('#sheet').hidden) return false; talk(n.node()); return true; }
function __folk(i){ const f = (AREA().folk || [])[i]; if (!f) return; try { folkTap(f); } catch(e) { console.warn('folk', e); } }
/* the sergeant stepped onto a tile in the 3D map: the story's position follows, and a trigger there opens */
function __step(x, y){
  if (!S || view !== 'explore') return false;
  if (S.pos.x === x && S.pos.y === y) return false;
  S.trail.unshift({x:S.pos.x, y:S.pos.y}); S.trail = S.trail.slice(0, 6); S.pos = {x, y}; tally('steps');
  const tr = AREA().triggers, ch = tileAt(x, y);
  if (tr && tr[ch] && DLG[tr[ch]] && $('#sheet').hidden) { save(); talk(tr[ch]); return true; }
  return false;
}
function __way(i){ const w = waysOf()[i]; if (w) talk(w.node); }

/* ---- the self-test's player (never used in play) ---- */
function __autoExplore(seen){
  const a = AREA(), vis = (a.npcs || []).filter(n => { try { return !n.show || n.show(); } catch(e) { return false; } });
  const want = vis.filter(n => { try { return n.fresh && n.fresh(); } catch(e) { return false; } });
  if (want.length) { talk(want[0].node()); return 'npc:' + want[0].id; }
  const ws = waysOf(); WAYS = ws; try { updWays(); } catch(e) {}
  /* the self-test follows the objective's lead, but a lead it has already tried a few times (a door that says "not yet") gives way to
     whoever and wherever it has tried least: someone on the map may still hold the word that opens it */
  const ld = (WAYS || []).find(w => w.lead), tired = ld && (seen[ld.node] || 0) >= 3;
  if (ld && !tired) { seen[ld.node] = (seen[ld.node] || 0) + 1; talk(ld.node); return 'way:' + ld.node; }
  const opts = ws.map(w => ({k:w.node, go:() => talk(w.node), tag:'way:' + w.node}))
    .concat(vis.map(n => ({k:'npc:' + n.id, go:() => talk(n.node()), tag:'npc*:' + n.id})));
  if (!opts.length) return '';
  let low = Infinity; opts.forEach(o => { low = Math.min(low, seen[o.k] || 0); });
  const pool = opts.filter(o => (seen[o.k] || 0) === low), o = pool[Math.floor(Math.random() * pool.length)];
  seen[o.k] = (seen[o.k] || 0) + 1;
  if (tired && o.k !== ld.node && opts.every(x => (seen[x.k] || 0) >= 1)) seen[ld.node] = 0;
  o.go(); return o.tag;
}
/* The squad as the self-test and Watch the AI play fight it. Before the old charge-and-swing (ai()), each soldier looks at its own
   kit the way a player would: mend or salve the badly hurt, pick up the fallen, rally a hurt squad, throw a sharper where it
   catches two or more and none of ours, blind the worst foe in reach, bash what is next to it, and mark a target for free. */
function __autoAb(u){
  const ok = k => u.ab && u.ab.includes(k) && abOk(u, k), sq = party().filter(p => !p.ally), fo = foes();
  const frac = p => p.hp / (p.maxhp || p.hp || 1), strainOk = c => (u.strain || 0) + c <= strMax();
  const lowest = list => list.slice().sort((a, b) => frac(a) - frac(b))[0];
  if (ok('argument') && strainOk(3)) { const t = AB.argument.tiles(u)[0]; if (t) return ['argument', t.x, t.y]; }
  for (const k of ['mend', 'salve']) if (ok(k) && (k !== 'mend' || strainOk(3))) {
    const t = lowest(AB[k].tiles(u).filter(p => !p.ally && frac(p) <= .3)); if (t) return [k, t.x, t.y]; }
  /* Mockra Whisper first (David, Dec 2: "you need to use Mockra's Whisper if you want to win"): the foe that hits hardest and has
     one of its own within reach spends its turn on them. A boss resists too often to be worth it while anything else will do. */
  if (ok('mockra') && strainOk(3) && fo.length >= 2) {
    const hit = f => { const d = f.dmg || [1, 6, 0]; return (d[0] * (d[1] + 1) / 2 + (d[2] || 0)) * (f.attacks || 1) + (f.atk || 0); };
    const cand = AB.mockra.tiles(u).map(f => { const own = fo.filter(o => o !== f).map(o => cheb(f, o)); const near = own.length ? Math.min(...own) : 99;
      /* better still (David, Dec 2): one standing next to our people, whose own side is a step or more away, has to walk out of
         reach to get at them, and every one of ours it leaves takes a free swing */
      let free = 0; try { if (near >= 2) free = threatsAt(f, f.x, f.y).filter(p => p.side === 'p').length; } catch(e) {}
      return {f, near, s:hit(f) * 3 + f.hp * .3 - (f.boss ? 40 : 0) - near * 2 + free * 25}; }).filter(c => c.near <= (c.f.mv || 4) + (c.f.rng || 1)).sort((a, b) => b.s - a.s)[0];
    if (cand) return ['mockra', cand.f.x, cand.f.y]; }
  for (const k of ['mend', 'salve']) if (ok(k) && (k !== 'mend' || strainOk(3))) {
    const t = lowest(AB[k].tiles(u).filter(p => !p.ally && frac(p) <= .45)); if (t) return [k, t.x, t.y]; }
  if (ok('rally') && sq.filter(p => cheb(u, p) <= 4 && frac(p) <= .6).length >= 2) return ['rally', u.x, u.y];
  for (const k of ['sharper', 'quorl', 'burner']) if (ok(k)) {
    const rng = AB[k].range || 4; let best = null, bs = 1;
    for (let y = 0; y < 10; y++) for (let x = 0; x < 8; x++) { if (cheb(u, {x, y}) > rng || wall(x, y)) continue;
      const near = q => Math.abs(q.x - x) <= 2 && Math.abs(q.y - y) <= 2; // the throw can scatter a step: keep our own two steps clear
      if (sq.some(near) || party().some(near)) continue;
      const n = fo.filter(f => Math.abs(f.x - x) <= 1 && Math.abs(f.y - y) <= 1).length;
      if (n > bs) { bs = n; best = {x, y}; } }
    if (best) return [k, best.x, best.y]; }
  if (ok('phantom') && strainOk(2)) { const t = AB.phantom.tiles(u).filter(f => !(f.blindTurns > 0) && sq.some(p => cheb(p, f) <= 2)).sort((a, b) => (b.boss - a.boss) || (b.hp - a.hp))[0]; if (t) return ['phantom', t.x, t.y]; }
  if (ok('shadowlash') && strainOk(4) && fo.length >= 2) { const t = AB.shadowlash.tiles(u).sort((a, b) => a.hp - b.hp)[0]; if (t) return ['shadowlash', t.x, t.y]; }
  if (ok('quickshot')) { const t = AB.quickshot.tiles(u).sort((a, b) => (b.boss - a.boss) || (a.hp - b.hp))[0]; if (t) return ['quickshot', t.x, t.y]; }
  if (ok('bash')) { const t = AB.bash.tiles(u).filter(f => !f.stun).sort((a, b) => (b.boss - a.boss) || (b.hp - a.hp))[0]; if (t) return ['bash', t.x, t.y]; }
  return null;
}
/* Watch the AI play: after the AI has lost the same fight twice on a harder setting, the watched run carries on on Story (the watch's own save only) */
function __watchEase(){ if (!S || (S.diff || 'soldier') === 'story') return false; S.diff = 'story'; return true; }
/* the self-playing squad never turns down a recruit (David, Dec 2: "if you are struggling don't turn down a recruit!"), and does not
   let one walk away when it has another choice */
const __JOIN = new Set(['c2_ellis_yes', 'c4_vell_join', 'c6_vell_yes', 'c7_ellis_take', 'c7_ellis_join']), __LOSE = new Set(['c5_through_ellis', 'c4_ellis_toc']);
function __choiceTag(i){ const c = curCh[+i]; const g = c && typeof c.go === 'string' ? c.go : ''; if (__JOIN.has(g)) return 'join'; if (__LOSE.has(g)) return 'lose'; /* spending a sharper or the like to soften a fight first, as a player would */ if (c && c.tag === 'uses 1 sharper') return 'prep'; return ''; }
/* a line per fight for the self-test log (FTR_FIGHTLOG): who won, in how many rounds, what the squad had left and what it used */
let __abN = {};
if (typeof checkEnd === 'function') { const __ce = checkEnd; checkEnd = function(){ const r = __ce.apply(this, arguments);
  if (B && B.over && !B.__lg && __fightLog) { B.__lg = 1; const sq = B.units.filter(u => u.side === 'p' && !u.ally);
    console.log('[fight] ' + B.id + ' round ' + B.round + ' ' + (foes().length ? 'LOST' : 'WON') + ' squad ' + sq.map(u => u.id + ':' + Math.max(0, u.hp) + '/' + u.maxhp).join(' ') + ' foes left ' + foes().length + ' used ' + JSON.stringify(__abN)); __abN = {}; }
  return r; }; }
let __fightLog = false; function __setFightLog(on){ __fightLog = !!on; }
function __autoBattle(){
  if (!B || B.over || B.busy || !B.cur) return '';
  const u = B.cur; if (u.side !== 'p' || u.ally) return '';
  const t = B.turn;
  if (B.acted) { if (B.__abTurn === t) { B.__abTurn = -1; endTurn(); return 'end:' + u.id; } }
  else if (B.__abTried !== t) { B.__abTried = t;
    try { if (u.ab && u.ab.includes('mark') && abOk(u, 'mark')) { const m = AB.mark.tiles(u).sort((a, b) => a.hp - b.hp)[0]; if (m) { useAb('mark', m.x, m.y); return 'ab:mark:' + u.id; } } } catch(e) {}
    let pick = null; try { pick = __autoAb(u); } catch(e) { pick = null; }
    if (pick) { const [k, x, y] = pick; B.__abTurn = t; __abN[k] = (__abN[k] || 0) + 1; useAb(k, x, y); return 'ab:' + k + ':' + u.id; } }
  B.busy = true; ai(u, t); return 'turn:' + u.id;
}
/* canvas helpers (017) and page fitting (024, 990): nothing to draw on */
function ell(){}
function glow(){}
function poly(){}
function dockSheet(){}
const mapClose = () => false;
function getComputedStyle(){ return {paddingBottom:'24px', paddingTop:'0px', getPropertyValue:() => ''}; }
/* the browser game's painted vistas and save-backup nag (019d, 035b): the desktop game paints in 3D and keeps its own saves */
const ART_ENDVISTA = {};
function ARTON(){ return false; }
function backupLine(){ return ''; }
function bindBackupLine(){}

/* ---- the fight as the 3D board draws it ---- */
let __uk = new Map(), __un = 0;
function __ukey(u){ if (!__uk.has(u)) __uk.set(u, 'u' + (++__un)); return __uk.get(u); }
function __battleView(){
  if (!B) return null;
  const my = !!(B.cur && B.cur.side === 'p' && !B.cur.ally && !B.over), keyOf = k => { const [x, y] = String(k).split(',').map(Number); return {x, y}; };
  const reach = []; if (B.reach) B.reach.forEach(n => { if (n.d) reach.push({x:n.x, y:n.y, bad:!!(B.hl && B.hl.aoo && B.hl.aoo.has(K(n.x, n.y)))}); });
  const atk = [], tgt = []; if (B.hl) { B.hl.atk.forEach(k => atk.push(keyOf(k))); B.hl.tgt.forEach(k => tgt.push(keyOf(k))); }
  const units = B.units.map(u => ({key:__ukey(u), id:u.id || '', kind:u.fig || u.kind || '', name:u.name || '', x:u.x, y:u.y, hp:u.hp, max:u.maxhp || u.hp, side:u.side, ally:!!u.ally, boss:!!u.boss,
    cur:u === B.cur, facing:u.facing || 1, fell:!!u.fell, burn:(u.burnTurns || 0) > 0, veil:(u.veilUntil || -1) >= B.round, rime:(u.rimeUntil || -1) >= B.round, dazzle:(u.dazzleUntil || -1) >= B.round}));
  const fx = B.fx.filter(f => !f.__seen).map(f => { f.__seen = 1; return {kind:f.kind, x:f.x, y:f.y, txt:f.txt || '', col:f.col || '', big:!!f.big, r:f.r || 1, from:f.from || null, to:f.to || null, dur:f.dur || 0}; });
  if (B.fx.length > 60) B.fx = B.fx.filter(f => performance.now() - f.t < 2000);
  const parts = {}; B.parts.forEach(p => { if (p.__seen) return; p.__seen = 1; const k = Math.round(p.x * 2) + ',' + Math.round(p.y * 2) + ',' + p.col; (parts[k] ||= {x:p.x, y:p.y, col:p.col, n:0}).n++; }); B.parts = [];
  let anim = null; if (B.anim && B.anim.u) anim = {key:__ukey(B.anim.u), tx:B.anim.tx, ty:B.anim.ty};
  const aim = B.aim ? {x:B.aim.x, y:B.aim.y, r:(AB[B.mode] && AB[B.mode].aoe) || 0} : null;
  return {map:B.def.map, dark:!!B.def.dark, open:!!B.def.open, style:B.def.style || '', title:B.def.title || '', my, busy:!!B.busy, over:!!B.over, mode:B.mode || '', moved:!!B.moved, acted:!!B.acted,
    rng:(my && !B.acted && B.cur.rng > 1 && !(B.mode && B.mode !== 'act')) ? B.cur.rng : 0, reach, atk, tgt, aim, follow:B.follow && B.follow.u === B.cur ? {x:B.follow.x, y:B.follow.y} : null,
    units, fires:B.fires.map(f => ({x:f.x, y:f.y})), smoke:(B.smoke || []).map(f => ({x:f.x, y:f.y})), stakes:(B.stakes || []).map(s => ({x:s.x, y:s.y})), fx, parts:Object.values(parts), anim, round:B.round};
}
/* a figure's look (018b's own spec), for the 3D figure that stands in for it */
function __figSpec(kind){
  const f = typeof FIG1 !== 'undefined' && FIG1[kind]; if (!f) return null;
  let got = null; const keep = fig1Man; fig1Man = (c, t, s) => { got = s; };
  try { f(null, 0, {phase:0, still:true}); } catch(e) {} fig1Man = keep;
  if (!got) return null;
  const out = {}; Object.keys(got).forEach(k => { const v = got[k]; if (typeof v !== 'function') out[k] = v; }); return out;
}

/* ---- saves (990's resume; the roster as the title screen lists it) ---- */
function resume(){
  $('#sheet').hidden = true; $('#modal').hidden = true; notes = []; titleAnim = null;
  migrate(S);
  if (S.scene === 'chend') return showChapterEnd();
  if (S.scene === 'finale') return showFinale(S.finPage || 0);
  if (S.scene === 'chintro') return showChapterIntro();
  if (S.scene === 'intro') { showIntro(); if (S.node) talk(S.node); return; }
  if (S.scene === 'battle') return startBattle(S.battle, S.bopt || {});
  if (S.bg && S.bg !== 'explore' && SCENES[S.bg] && S.node) { sceneShell(S.bg); talk(S.node); return; }
  startExplore(); if (S.node) talk(S.node);
}
function __saves(){ return roster().list.filter(e => !e.book).map(e => ({id:e.id, name:e.name, ch:e.ch, lvl:e.lvl, where:e.where || '', done:!!e.done, diff:e.diff || 'soldier', upd:e.upd || 0})); }
function __loadSlot(id){ const s = loadSlot(id); if (!s) { dropSlot(id); return false; } S = s; resume(); return true; }
function __dropSlot(id){ dropSlot(id); }
function __saveNow(){ if (S) save(); }

/* ---- the keyboard, as the browser game has it (990): Esc closes the top overlay, 1-9 pick, arrows/WASD walk, Space talks ---- */
const OVERLAYS = ['#chars', '#settings', '#modal', '#mg', '#fly'];
const ovOpen = () => OVERLAYS.some(s => { const e = $(s); return e && !e.hidden; }), picksOpen = () => !$('#modal').hidden && !!$('#modal .picks');
function backTop(){
  if (!$('#cardfx').hidden) { const cf = $('#cardfx'), b = cf.dataset.shown ? cf.querySelector('#cfGo') : null; if (b) b.click(); else cf.click(); return true; }
  if (picksOpen()) return true;
  if (!$('#chars').hidden) { AUDIO.play('click'); closeChars(); return true; }
  if (!$('#settings').hidden) { AUDIO.play('click'); $('#settings').hidden = true; $('#settings').innerHTML = ''; return true; }
  if (typeof rosterBackOne === 'function' && rosterBackOne()) { AUDIO.play('click'); return true; }
  if (!$('#modal').hidden) { AUDIO.play('click'); $('#modal').hidden = true; return true; }
  if (mgOpenNow()) { if (MG.leave) MG.leave(); return true; }
  return false;
}
function __back(){ return backTop(); }
window.addEventListener('keydown', e => {
  if (e.defaultPrevented || picksOpen()) return;
  const k = e.key, low = k.length === 1 ? k.toLowerCase() : k, dig = /^[1-9]$/.test(k) ? +k : 0, go = k === 'Enter' || k === ' ';
  const press = el => { if (!el || el.disabled) return false; e.preventDefault(); el.click(); return true; };
  if (!$('#cardfx').hidden) { if (go) { const b = $('#cardfx').querySelector('button:not([disabled])'); if (b) press(b); else { e.preventDefault(); $('#cardfx').click(); } } return; }
  if (k === 'Escape' && ovOpen()) { e.preventDefault(); backTop(); return; }
  if (ovOpen()) return;
  const sh = $('#sheet');
  if (!sh.hidden) {
    if (dig) { press(sh.querySelectorAll('.choice')[dig - 1]); return; }
    if (go) { const d = $('#dice'); if (d) { e.preventDefault(); d.click(); return; } const cs = [...sh.querySelectorAll('.choice:not([disabled])')]; if (cs.length === 1) press(cs[0]); }
    return;
  }
  if (!S) return;
  if (view === 'battle' && B) {
    const mine = B.cur && B.cur.side === 'p' && !B.cur.ally && !B.over;
    if (k === 'Escape' && mine && B.mode && B.mode !== 'act') { e.preventDefault(); B.mode = 'act'; B.aim = null; updBattleUI(); return; }
    if (mine && dig) { press($('#ubar').querySelectorAll('.abil [data-k]')[dig - 1]); return; }
    if (mine && (k === ' ' || low === 'e')) { press($('#bEnd')); return; }
  }
  if (view === 'explore' && !walking) {
    const dir = {ArrowUp:[0,-1], ArrowDown:[0,1], ArrowLeft:[-1,0], ArrowRight:[1,0], w:[0,-1], s:[0,1], a:[-1,0], d:[1,0]}[low];
    if (dir && e.dir) { e.preventDefault(); exploreTap(S.pos.x + e.dir[0], S.pos.y + e.dir[1]); return; }
    if (dir) { e.preventDefault(); exploreTap(S.pos.x + dir[0], S.pos.y + dir[1]); return; }
    if ((k === ' ' || low === 'e' || k === 'Enter')) { const n = AREA().npcs.find(n => (!n.show || n.show()) && cheb(S.pos, n) <= 1) || folkNow().find(p => cheb(S.pos, p) <= 1); if (n) { e.preventDefault(); exploreTap(n.x, n.y); } return; }
  }
  if (low === 'j' || low === 'p' || low === 'm') { e.preventDefault(); AUDIO.play('click'); openModal(low === 'j' ? 'journal' : low === 'm' ? 'maps' : 'pack'); return; }
  if (low === 'c') { e.preventDefault(); AUDIO.play('click'); openChars(0); return; }
  if (k === 'Escape') { e.preventDefault(); AUDIO.play('click'); openSettings(); return; }
  if (go && view !== 'explore' && view !== 'battle') press($('#app .btn.primary:not([disabled])'));
});
/* the 3D map walks in the camera's frame: one tile in a given direction */
function __walkDir(dx, dy){ if (!S || view !== 'explore' || walking || !$('#sheet').hidden || ovOpen()) return false; exploreTap(S.pos.x + dx, S.pos.y + dy); return true; }
function __tap(x, y){ if (!S || view !== 'explore') return; exploreTap(x, y); }
function __walking(){ return !!walking; }
function __pos(){ if (!S || !S.pos) return null; let mates = []; try { mates = SQUAD().filter(k => k !== 'sgt' && TPL[k] && !(S.dead && S.dead[k]) && !mateAway(k)).slice(0, 5); } catch(e) {}
  return {x:S.pos.x, y:S.pos.y, trail:(S.trail || []).slice(0, 6), mates, walking:!!walking, sheet:!$('#sheet').hidden}; }
function __sceneKind(){ return S ? (S.bg || '') : ''; }
function __sceneSub(){ const e = $('#app .hud .sub'); return e ? (e.textContent || '') : ''; }
