const ROW_H = 18;
const HEADER_H = 52;
const SECTION_HEAD = 38;
const SECTION_PAD = 14;
// Keep a package and its box wide enough for the header and title text.
const SECTION_MIN_W = 300;
const PACKAGE_MIN_W = 400;
const GAP = 18;
const LAYOUT_PAD = 90;
const CLASS_Z = 0.28;
const FULL_Z = 0.78;
const LABEL_Z = 0.78;
const PHONE = window.matchMedia('(max-width: 820px), (pointer: coarse) and (max-height: 600px)');
const MONO = 'ui-monospace, "SFMono-Regular", Menlo, Consolas, "Liberation Mono", monospace';
const SANS = 'Inter, ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif';

const SPECIAL_EDGE_TARGETS = new Set(['shared/log.gd', 'shared/perf.gd', 'config/api.gd']);

const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));

const dom = {
  viewport: $('#viewport'),
  world: $('#world'),
  guides: $('#guides'),
  packages: $('#packages'),
  sections: $('#sections'),
  classes: $('#classes'),
  edges: $('#edges'),
  edgeDefs: $('#edge-defs'),
  classEdges: $('#class-edges'),
  classTypeEdges: $('#class-type-edges'),
  labels: $('#labels'),
  grid: $('#grid'),
  sidebar: $('#sidebar'),
  sidebarOpen: $('#sidebar-open'),
  sidebarScrim: $('#sidebar-scrim'),
  sectionList: $('#section-list'),
  sideTitle: $('#side-title'),
  search: $('#search'),
  searchResults: $('#search-results'),
  stats: $('#stats'),
  inspector: $('#inspector'),
  inspectorEmpty: $('#inspector-empty'),
  inspectorContent: $('#inspector-content'),
  inspectorToggle: $('#inspector-toggle'),
  inspectorClose: $('#inspector-close'),
  zoomLabel: $('#zoom-label'),
  cursorLabel: $('#cursor-label'),
  minimap: $('#minimap'),
  minimapSvg: $('#minimap-svg'),
  tooltip: $('#tooltip'),
  loading: $('#loading'),
  loadingText: $('#loading-text'),
  toast: $('#toast'),
  fitSection: $('#fit-section'),
  relationsPanel: $('#relations-panel'),
  helpPanel: $('#help-panel'),
  docModal: $('#doc-modal'),
  docTitle: $('#doc-title'),
  docText: $('#doc-text'),
};

const state = {
  graph: null,
  scope: 'shipped',
  cards: new Map(),
  packageSections: [],
  packageGroups: [],
  zoneLines: [],
  sections: [],
  sectionMap: new Map(),
  edges: [],
  typeEdges: [],
  bounds: { w: 1, h: 1 },
  cam: { x: 0, y: 0, z: 0.2 },
  selected: null,
  selectedMember: '',
  selectedPackage: null,
  selectedPackageCards: new Set(),
  selectedPackageNeighbors: new Set(),
  selectedPackageIncoming: new Set(),
  selectedPackageOutgoing: new Set(),
  expanded: new Set(),
  components: new Set(),
  modules: new Map(),
  moduleOrder: [],
  resourceBox: null,
  selectedSection: null,
  focus: false,
  inspectorOpen: false,
  initialized: false,
  layers: { extends: true, preload: true, load: true, runtime: true, type: true, static: true, game: true, basegame: true, special: false, edgesOnSelection: true },
  search: [],
  searchSel: -1,
  searchTimer: 0,
  hashTimer: 0,
  cardSeq: 0,
};

const measureCanvas = document.createElement('canvas');
const measureCtx = measureCanvas.getContext('2d');

/* ------------------------------------------------------------------ colors */

const GROUP_HUES = {
  entry: 210,
  config: 95,
  world: 185,
  hud: 350,
  dialogue: 32,
  audio: 320,
  mares: 275,
  history: 70,
  anatomy: 45,
  body_change: 5,
  body: 245,
  integrations: 215,
  stool: 30,
  debug: 160,
  act_lock: 215,
  act: 270,
  heat: 15,
  player_initiator: 205,
  mare_initiator: 330,
  shared: 180,
  game: 215,
  tests: 200,
  tools: 220,
  pose: 75,
  other: 0,
};

function displayName(file) {
  return file.path;
}

function groupColor(key) {
  if (String(key).startsWith('external:')) return 'hsl(215 32% 52%)';
  const top = key.split('/')[0];
  const hue = GROUP_HUES[top] ?? 210;
  return `hsl(${hue} 58% 60%)`;
}

/* ------------------------------------------------------------------- load */

async function boot() {
  bindUI();
  const params = new URLSearchParams(location.search);
  const hash = parseHash();
  const scope = hash.scope === 'all' || params.get('scope') === 'all' ? 'all' : 'shipped';
  await loadGraph(scope, {
    initial: true,
    select: params.get('select') || '',
    hash,
  });
  const query = params.get('q');
  if (query) {
    dom.search.value = query;
    runSearch();
  }
}

async function loadGraph(scope, options = {}) {
  setLoading(true, options.initial ? 'scanning the working tree…' : 'rescanning…');
  state.scope = scope;
  updateScopeButtons();
  const before = state.initialized ? screenCenterWorld() : null;
  const previous = state.selected;
  try {
    const suffix = options.refresh ? '&refresh=1' : '';
    const api = window.__DIAGRAM_API__ || '/api/graph';
    const response = await fetch(`${api}?scope=${scope}${suffix}`, { cache: 'no-store' });
    if (!response.ok) throw new Error((await response.text()) || `HTTP ${response.status}`);
    const graph = await response.json();
    setGraph(graph);
    if (options.initial) {
      if (options.hash && Number.isFinite(options.hash.z) && Number.isFinite(options.hash.x)
          && Number.isFinite(options.hash.y)) {
        centerWorld(options.hash.x, options.hash.y, options.hash.z);
      } else {
        fitAll();
      }
      if (options.select) {
        const [file, member] = String(options.select).split('#', 2);
        revealSelection(file, member || '');
      } else if (options.hash && options.hash.class) {
        revealSelection(options.hash.class, options.hash.member || '');
      } else if (options.hash && options.hash.section) {
        fitSection(options.hash.section);
      }
      state.initialized = true;
    } else if (options.preserve) {
      if (previous && state.cards.has(previous)) {
        selectFile(previous, { zoom: false, quiet: true });
        if (before) centerWorld(before.x, before.y, state.cam.z);
      } else if (before) {
        centerWorld(before.x, before.y, state.cam.z);
      }
      const stats = graph.stats;
      toast(`rebuilt in ${graph.scan_ms} ms · ${stats.files} files · ${stats.members} members · ${stats.edges} edges`);
    } else {
      fitAll();
    }
    state.initialized = true;
  } catch (error) {
    setLoading(false);
    toast(`scan failed: ${error.message || error}`, true);
    console.error(error);
  } finally {
    setLoading(false);
  }
}

function setGraph(graph) {
  state.graph = graph;
  const previous = state.selected;
  state.selectedPackage = null;
  state.selectedPackageCards = new Set();
  state.selectedPackageNeighbors = new Set();
  state.selectedPackageIncoming = new Set();
  state.selectedPackageOutgoing = new Set();
  state.cards.clear();
  state.sections = [];
  state.sectionMap.clear();
  state.edges = [];
  state.typeEdges = [];
  state.selectedSection = null;
  state.focus = false;
  dom.classes.replaceChildren();
  dom.packages.replaceChildren();
  dom.sections.replaceChildren();
  dom.labels.replaceChildren();
  dom.searchResults.hidden = true;
  state.components = new Set((graph.components || []).map((row) => row.id));
  state.modules = new Map((graph.modules || []).map((row) => [String(row.id), row]));
  state.moduleOrder = (graph.modules || []).map((row) => String(row.id));
  buildModel(graph);
  state.expanded = new Set([...state.expanded].filter((id) => state.cards.has(id)));
  state.selected = previous && state.cards.has(previous) ? previous : null;
  renderPackages();
  renderSections();
  renderEdges();
  buildSearchIndex();
  renderSidebar();
  renderStats();
  if (state.selected && state.cards.has(state.selected)) {
    selectFile(state.selected, { zoom: false, quiet: true });
  } else {
    showInspectorEmpty();
    setInspector(false);
  }
  applyLayers();
  if (state.initialized) {
    // applyCamera will mount what the restored camera sees.
    applyCamera();
  }
}

/* ----------------------------------------------------------------- model */

function buildModel(graph) {
  for (const file of graph.files) state.cards.set(file.id, buildCard(file));
  state.packageSections = buildPackageSections(graph);
  layoutMap();
}

function buildPackageSections(graph) {
  const map = new Map();
  const sections = [];
  for (const section of graph.sections) {
    const model = {
      key: section.key,
      label: section.label,
      order: section.order,
      kind: section.kind,
      family: section.key,
      layer: null,
      color: groupColor(section.key),
      cards: [],
      w: 0,
      h: 0,
      x: 0,
      y: 0,
      el: null,
      columns: [],
    };
    sections.push(model);
    map.set(section.key, model);
  }
  for (const card of state.cards.values()) {
    applyCardDetail(card);
    const section = map.get(card.file.section);
    if (section) section.cards.push(card);
  }
  for (const section of sections) {
    section.cards.sort((a, b) => {
      if (a.file.facade !== b.file.facade) return a.file.facade ? -1 : 1;
      return a.file.path.localeCompare(b.file.path);
    });
  }
  return sections;
}

function clonePackageSections() {
  return state.packageSections.map((section) => ({
    ...section,
    cards: section.cards.slice(),
    w: 0,
    h: 0,
    x: 0,
    y: 0,
    el: null,
    columns: [],
  }));
}

function layoutMap() {
  state.sectionMap = new Map();
  layoutPackageMode();
  state.sectionMap = new Map(state.sections.map((section) => [section.key, section]));
  buildEdges();
  buildNeighbors();
}

const PACKAGE_HEAD = 34;
const PACKAGE_PAD = 16;
const ZONE_GAP = 140;
const BASE_PACKAGES = ['game', 'other'];
const RESOURCE_BOX_W = 380;

function isBaseKey(key) {
  return BASE_PACKAGES.includes(String(key).split('/')[0]) || String(key).startsWith('external:');
}

function baseRank(item) {
  const key = String(item.key);
  if (key === 'game') return 0;
  if (key.startsWith('external:')) return 1;
  return 2;
}
const RESOURCE_BOX_H = 58;

function moduleFor(key) {
  const top = String(key).split('/')[0];
  if (top === 'entry') return state.modules.get('main.gd') || null;
  return state.modules.get(top) || null;
}

function layerFor(key) {
  const row = moduleFor(key);
  return row ? String(row.layer || '').toLowerCase() : '';
}

function moduleRank(item) {
  const key = item.key === 'entry' ? 'main.gd' : item.key.split('/')[0];
  const index = state.moduleOrder.indexOf(key);
  return index < 0 ? Number.MAX_SAFE_INTEGER : index;
}

function layoutPackageMode() {
  state.packageGroups = [];
  state.zoneLines = [];
  state.resourceBox = null;
  state.sections = clonePackageSections();
  for (const section of state.sections) layoutSection(section);
  const nestedTops = new Set();
  for (const section of state.sections) {
    if (section.key.includes('/')) nestedTops.add(section.key.split('/')[0]);
  }
  const groups = new Map();
  const standalone = [];
  for (const section of state.sections) {
    const top = section.key.split('/')[0];
    if (!nestedTops.has(top)) {
      standalone.push(section);
      continue;
    }
    let group = groups.get(top);
    if (!group) {
      group = {
        key: top,
        label: top,
        color: groupColor(top),
        order: section.order,
        sections: [],
        x: 0,
        y: 0,
        w: 0,
        h: 0,
        el: null,
      };
      groups.set(top, group);
    }
    group.order = Math.min(group.order, section.order);
    group.sections.push(section);
    section.packageKey = top;
  }
  state.packageGroups = [...groups.values()].sort((a, b) => a.order - b.order);
  for (const group of state.packageGroups) layoutPackageGroup(group);

  let items = [...state.packageGroups, ...standalone];
  if (!state.layers.basegame) {
    items = items.filter((item) => !isBaseKey(item.key));
    state.packageGroups = state.packageGroups.filter((group) => !isBaseKey(group.key));
    state.sections = state.sections.filter((section) => !isBaseKey(section.key));
  }
  const zones = { shared: [], feature: [], core: [], base: [] };
  for (const item of items) {
    const key = item.key.split('/')[0];
    const layer = layerFor(key);
    if (key === 'shared' || layer === 'shared') zones.shared.push(item);
    else if (isBaseKey(key)) zones.base.push(item);
    else if (layer === 'core') zones.core.push(item);
    else zones.feature.push(item);
  }
  zones.feature.sort((a, b) => moduleRank(a) - moduleRank(b) || (a.order ?? 0) - (b.order ?? 0));
  zones.core.sort((a, b) => moduleRank(a) - moduleRank(b) || (a.order ?? 0) - (b.order ?? 0));
  zones.base.sort((a, b) => baseRank(a) - baseRank(b)
    || String(a.key).localeCompare(String(b.key)));

  const sharedWidth = rowExtent(zones.shared);
  const featureWidth = rowExtent(zones.feature);
  const coreWidth = rowExtent(zones.core);
  const baseWidth = rowExtent(zones.base);
  const contentWidth = Math.max(sharedWidth, featureWidth, coreWidth, baseWidth, RESOURCE_BOX_W);

  let y = LAYOUT_PAD;
  if (zones.shared.length) {
    const sharedX = LAYOUT_PAD + Math.max(0, (contentWidth - sharedWidth) / 2);
    y = placeItemStream(zones.shared, sharedX, y, Infinity).bottom;
  }
  if (zones.feature.length) {
    y += ZONE_GAP;
    state.zoneLines.push({ x: LAYOUT_PAD, y: y - ZONE_GAP / 2, w: contentWidth });
    const featureX = LAYOUT_PAD + Math.max(0, (contentWidth - featureWidth) / 2);
    y = placeItemStream(zones.feature, featureX, y, Infinity).bottom;
  }
  if (zones.core.length) {
    y += ZONE_GAP;
    state.zoneLines.push({ x: LAYOUT_PAD, y: y - ZONE_GAP / 2, w: contentWidth });
    const coreX = LAYOUT_PAD + Math.max(0, (contentWidth - coreWidth) / 2);
    y = placeItemStream(zones.core, coreX, y, Infinity).bottom;
  }
  if (zones.base.length) {
    y += ZONE_GAP;
    state.zoneLines.push({ x: LAYOUT_PAD, y: y - ZONE_GAP / 2, w: contentWidth });
    const baseX = LAYOUT_PAD + Math.max(0, (contentWidth - baseWidth) / 2);
    y = placeItemStream(zones.base, baseX, y, Infinity).bottom;
  }
  y += ZONE_GAP;
  state.zoneLines.push({ x: LAYOUT_PAD, y: y - ZONE_GAP / 2, w: contentWidth });
  state.resourceBox = {
    x: LAYOUT_PAD + Math.max(0, (contentWidth - RESOURCE_BOX_W) / 2),
    y,
    w: RESOURCE_BOX_W,
    h: RESOURCE_BOX_H,
    label: 'assets/ + shaders/ · free resource trees',
    el: null,
  };
  y += RESOURCE_BOX_H;
  state.bounds = { w: LAYOUT_PAD * 2 + contentWidth, h: y + LAYOUT_PAD };
}

function isComponentKey(key) {
  return state.components.has(key.split('/')[0]);
}

function rowExtent(items) {
  if (items.length === 0) return 0;
  return items.reduce((sum, item) => sum + item.w, 0) + GAP * (items.length - 1);
}

function placeItemStream(items, x0, y0, rowWidth) {
  let x = x0;
  let y = y0;
  let rowHeight = 0;
  let right = x0;
  let bottom = y0;
  for (const item of items) {
    if (Number.isFinite(rowWidth) && x > x0 && x + item.w > rowWidth) {
      x = x0;
      y += rowHeight + GAP;
      rowHeight = 0;
    }
    item.x = x;
    item.y = y;
    placeItemCards(item);
    right = Math.max(right, x + item.w);
    bottom = Math.max(bottom, y + item.h);
    x += item.w + GAP;
    rowHeight = Math.max(rowHeight, item.h);
  }
  return { x: x0, y: y0, w: right - x0, h: bottom - y0, right, bottom };
}

function placeItemCards(item) {
  if (item.sections) {
    for (const section of item.sections) {
      section.x = item.x + PACKAGE_PAD + section.relX;
      section.y = item.y + PACKAGE_HEAD + PACKAGE_PAD + section.relY;
      for (const card of section.cards) {
        card.x = section.x + card.relX;
        card.y = section.y + card.relY;
        card.section = section;
      }
    }
  } else {
    for (const card of item.cards) {
      card.x = item.x + card.relX;
      card.y = item.y + card.relY;
      card.section = item;
    }
  }
}

function layoutPackageGroup(group) {
  const sections = group.sections.slice().sort((a, b) => a.order - b.order);
  const area = sections.reduce((sum, section) => sum + (section.w + GAP) * (section.h + GAP), 0);
  const rowWidth = clamp(Math.sqrt(Math.max(1, area)) * 1.35, 3600, 16000);
  let x = 0;
  let y = 0;
  let rowHeight = 0;
  let contentWidth = 0;
  for (const section of sections) {
    if (x > 0 && x + section.w > rowWidth) {
      x = 0;
      y += rowHeight + GAP;
      rowHeight = 0;
    }
    section.relX = x;
    section.relY = y;
    x += section.w + GAP;
    rowHeight = Math.max(rowHeight, section.h);
    contentWidth = Math.max(contentWidth, x - GAP);
  }
  group.sections = sections;
  group.order = sections[0]?.order ?? group.order;
  group.w = Math.max(contentWidth + PACKAGE_PAD * 2, PACKAGE_MIN_W);
  group.h = PACKAGE_HEAD + PACKAGE_PAD + y + rowHeight + PACKAGE_PAD;
}

function applyCardDetail(card) {
  if (state.expanded.has(card.id)) {
    card.w = card.fullW;
    card.h = card.fullH;
  } else {
    card.w = card.nameW;
    card.h = card.nameH;
  }
}

function buildCard(file) {
  const rows = buildRows(file);
  const flagCount = flagCountOf(file);
  const fullW = measureCard(file, rows, flagCount);
  const fullH = HEADER_H + Math.max(1, rows.length) * ROW_H + 8;
  const nameW = measureName(displayName(file), flagCount);
  const nameH = 30;
  const card = {
    id: file.id,
    file,
    rows,
    fullW,
    fullH,
    nameW,
    nameH,
    w: fullW,
    h: fullH,
    x: 0,
    y: 0,
    relX: 0,
    relY: 0,
    rowByKey: new Map(),
    el: null,
    mode: '',
    section: null,
  };
  rows.forEach((row, index) => {
    if (row.key) card.rowByKey.set(row.key, index);
  });
  return card;
}

const MEMBER_GROUPS = [
  ['signal', 'SIGNALS'],
  ['enum', 'ENUMS'],
  ['const', 'CONSTANTS'],
  ['var', 'FIELDS'],
  ['func', 'METHODS'],
  ['class', 'INNER CLASSES'],
];

const BADGES = { func: 'M', var: 'F', const: 'C', signal: 'S', enum: 'E', class: 'K' };

function buildRows(file) {
  const rows = [];
  addMemberRows(file.members || [], 0, '', rows);
  if (rows.length === 0) {
    rows.push({ kind: 'empty', text: file.external ? 'external class (not scanned)' : 'no declarations' });
  }
  return rows;
}

function addMemberRows(members, depth, prefix, rows) {
  for (const [kind, label] of MEMBER_GROUPS) {
    const subset = members.filter((member) => member.k === kind);
    if (subset.length === 0) continue;
    rows.push({ kind: 'compartment', label, count: subset.length, depth });
    for (const member of subset) {
      const path = prefix + member.n;
      const text = memberText(member);
      rows.push({
        kind: 'member',
        memberKind: kind,
        key: path,
        name: member.n,
        text,
        line: member.line || 0,
        doc: member.doc || '',
        private: Boolean(member.priv || member.n.startsWith('_')),
        static: Boolean(member.static),
        exported: Boolean(member.exp),
        indent: depth * 14,
        depth,
      });
      if (kind === 'class' && member.members && member.members.length) {
        addMemberRows(member.members, depth + 1, path + '.', rows);
      }
    }
  }
}

function memberText(member) {
  let prefix = '';
  if (member.k === 'func' && member.static) prefix = 'static ';
  if (member.k === 'var' && member.static) prefix = 'static ';
  const signature = String(member.sig || member.n || '').replace(/\s+/g, ' ').trim();
  return prefix + signature;
}

function measureName(label, flagCount = 0) {
  measureCtx.font = `650 12px ${MONO}`;
  return Math.max(96, Math.ceil(measureCtx.measureText(label).width + 48 + flagCount * 20));
}

function measureCard(file, rows, flagCount = 0) {
  measureCtx.font = `600 14px ${MONO}`;
  let width = measureCtx.measureText(displayName(file)).width + 150 + flagCount * 20;
  measureCtx.font = `9px ${MONO}`;
  width = Math.max(width, measureCtx.measureText(
    `${file.section} · extends ${file.base || 'Object'} · ${file.member_count} declarations`,
  ).width + 24);
  for (const row of rows) {
    measureCtx.font = row.kind === 'compartment'
      ? `650 10px ${SANS}`
      : row.kind === 'empty' ? `11px ${MONO}` : `12px ${MONO}`;
    let text = row.text || row.label || '';
    if (row.kind === 'compartment') text = `${row.label} ${row.count}`;
    if (row.kind === 'member') {
      text = `${BADGES[row.memberKind] || '·'} ${row.static ? 'static ' : ''}${row.text}`;
    }
    const indent = row.indent || 0;
    width = Math.max(width, measureCtx.measureText(text).width + indent + 38);
  }
  return Math.max(300, Math.ceil(width));
}

/* ---------------------------------------------------------------- layout */

function layoutSection(section) {
  if (section.cards.length === 0) {
    section.w = SECTION_MIN_W;
    section.h = SECTION_HEAD + SECTION_PAD * 2;
    section.columns = [];
    return;
  }
  const totalHeight = section.cards.reduce((sum, card) => sum + card.h + GAP, 0);
  const targetCols = Math.max(1, Math.round(Math.sqrt(totalHeight / 620)));
  const columns = Array.from(
    { length: Math.max(1, Math.min(section.cards.length, targetCols, 14)) },
    () => ({ cards: [], h: 0, w: 0 }),
  );
  for (const card of section.cards) {
    let target = 0;
    for (let index = 1; index < columns.length; index += 1) {
      if (columns[index].h < columns[target].h) target = index;
    }
    columns[target].cards.push(card);
    columns[target].h += card.h + GAP;
    columns[target].w = Math.max(columns[target].w, card.w);
  }
  let offset = 0;
  let tallest = 0;
  for (const column of columns) {
    let y = 0;
    for (const card of column.cards) {
      card.relX = SECTION_PAD + offset;
      card.relY = SECTION_HEAD + SECTION_PAD + y;
      y += card.h + GAP;
    }
    tallest = Math.max(tallest, column.h);
    offset += column.w + GAP;
  }
  section.columns = columns;
  section.w = Math.max(offset - GAP + SECTION_PAD * 2, SECTION_MIN_W);
  section.h = SECTION_HEAD + SECTION_PAD * 2 + tallest;
}

/* ----------------------------------------------------------------- edges */

function isBaseCard(card) {
  return card.file.scope === 'game' || card.file.scope === 'other'
    || card.file.scope === 'external';
}

function edgePairKey(first, second) {
  return first < second ? `${first}\u0000${second}` : `${second}\u0000${first}`;
}

function primaryKind(kinds) {
  for (const kind of ['extends', 'preload', 'load', 'runtime', 'type']) {
    if (kinds.has(kind)) return kind;
  }
  return 'preload';
}

function edgeLinks(edge) {
  return edge.links && edge.links.length ? edge.links : [{ s: edge.s, t: edge.t }];
}

function buildEdges() {
  state.edges = [];
  state.typeEdges = [];
  const pairs = new Map();
  const memberPairs = new Map();
  const usable = (source, target) => Boolean(source && target && source.id !== target.id
    && (state.layers.basegame || (!isBaseCard(source) && !isBaseCard(target))));

  const add = (edge, isType) => {
    if (state.layers.special && SPECIAL_EDGE_TARGETS.has(edge.t)) return;
    const source = state.cards.get(edge.s);
    const target = state.cards.get(edge.t);
    if (!usable(source, target)) return;
    const key = edgePairKey(edge.s, edge.t);
    let row = pairs.get(key);
    if (!row) {
      row = {
        s: edge.s, t: edge.t, links: [], kinds: new Set(), aliases: new Set(),
        roles: new Set(), count: 0, structural: false, static: false,
      };
      pairs.set(key, row);
    }
    if (!row.links.some((link) => link.s === edge.s && link.t === edge.t)) {
      row.links.push({ s: edge.s, t: edge.t });
    }
    row.kinds.add(isType ? 'type' : edge.k);
    if (!isType) row.structural = true;
    row.count += edge.count || 1;
    row.static = row.static || Boolean(edge.static);
    for (const alias of edge.aliases || []) row.aliases.add(alias);
    for (const role of edge.roles || []) row.roles.add(role);
  };

  for (const edge of state.graph.edges) add(edge, false);
  for (const edge of state.graph.type_edges) add(edge, true);

  for (const edge of state.graph.member_edges || []) {
    if (state.layers.special && SPECIAL_EDGE_TARGETS.has(edge.t)) continue;
    const source = state.cards.get(edge.s);
    const target = state.cards.get(edge.t);
    if (!usable(source, target)) continue;
    const key = edgePairKey(edge.s, edge.t);
    let rows = memberPairs.get(key);
    if (!rows) {
      rows = new Map();
      memberPairs.set(key, rows);
    }
    const memberKey = `${edge.s}|${edge.sm}|${edge.t}|${edge.tm}`;
    let row = rows.get(memberKey);
    if (!row) {
      row = {
        s: edge.s, sm: edge.sm, t: edge.t, tm: edge.tm,
        kinds: new Set(), aliases: new Set(), roles: new Set(),
        count: 0, structural: false,
      };
      rows.set(memberKey, row);
    }
    row.kinds.add(edge.k);
    if (edge.k !== 'type') row.structural = true;
    row.count += edge.count || 1;
    for (const alias of edge.aliases || []) row.aliases.add(alias);
    for (const role of edge.roles || []) row.roles.add(role);
  }

  for (const [key, row] of pairs) {
    const source = state.cards.get(row.s);
    const target = state.cards.get(row.t);
    if (!source || !target) continue;
    const members = memberPairs.get(key);
    const expanded = state.expanded.has(row.s) || state.expanded.has(row.t);
    const rows = expanded && members && members.size ? [...members.values()] : [row];
    for (const item of rows) {
      let out;
      if (item === row) {
        out = {
          s: row.s, t: row.t, links: row.links, k: primaryKind(row.kinds),
          kinds: [...row.kinds], aliases: [...row.aliases], roles: [...row.roles],
          count: row.count, static: row.static, source, target,
          path: classPath(source, target), el: null, member: false,
          isType: !row.structural, both: row.links.length > 1,
        };
      } else {
        const memberSource = state.cards.get(item.s);
        const memberTarget = state.cards.get(item.t);
        if (!memberSource || !memberTarget) continue;
        out = {
          s: item.s, sm: item.sm, t: item.t, tm: item.tm,
          links: [{ s: item.s, t: item.t }], k: primaryKind(item.kinds),
          kinds: [...item.kinds], aliases: [...item.aliases], roles: [...item.roles],
          count: item.count, static: false, source: memberSource, target: memberTarget,
          path: memberPath(memberSource, memberTarget, item.sm, item.tm),
          el: null, member: true, isType: !item.structural, both: false,
        };
      }
      out.game = out.k !== 'runtime'
        && (isBaseCard(out.source) || isBaseCard(out.target));
      (out.isType ? state.typeEdges : state.edges).push(out);
    }
  }
}

function memberRowY(card, memberPath) {
  if (!memberPath) return null;
  if (!state.expanded.has(card.id)) return null;
  const index = card.rowByKey.get(memberPath);
  if (index === undefined) return null;
  return card.y + HEADER_H + index * ROW_H + ROW_H / 2;
}

/* A card is a pill at the names level and a header plus rows when expanded, so the anchor is the
   middle of the box the reader sees, never the expanded header's height. */
function anchorY(card) {
  return card.y + (state.expanded.has(card.id) ? HEADER_H : card.h) / 2;
}

function memberPath(source, target, sm, tm) {
  const sy = memberRowY(source, sm);
  const ty = memberRowY(target, tm);
  if (sy === null && ty === null) return classPath(source, target);
  const right = target.x + target.w / 2 >= source.x + source.w / 2;
  const sx = right ? source.x + source.w : source.x;
  const tx = right ? target.x : target.x + target.w;
  const sY = sy === null ? anchorY(source) : sy;
  const tY = ty === null ? anchorY(target) : ty;
  const mid = (sx + tx) / 2;
  return `M ${sx} ${sY} C ${mid} ${sY}, ${mid} ${tY}, ${tx} ${tY}`;
}

function classPath(source, target) {
  const sc = { x: source.x + source.w / 2, y: anchorY(source) };
  const tc = { x: target.x + target.w / 2, y: anchorY(target) };
  const dx = tc.x - sc.x;
  const dy = tc.y - sc.y;
  if (Math.abs(dx) >= Math.abs(dy)) {
    const sx = dx >= 0 ? source.x + source.w : source.x;
    const tx = dx >= 0 ? target.x : target.x + target.w;
    const mid = (sx + tx) / 2;
    return `M ${sx} ${sc.y} C ${mid} ${sc.y}, ${mid} ${tc.y}, ${tx} ${tc.y}`;
  }
  const sy = dy >= 0 ? source.y + source.h : source.y;
  const ty = dy >= 0 ? target.y : target.y + target.h;
  const mid = (sy + ty) / 2;
  return `M ${sc.x} ${sy} C ${sc.x} ${mid}, ${tc.x} ${mid}, ${tc.x} ${ty}`;
}

function edgeVisible(edge) {
  if (edge.static && !state.layers.static) return false;
  if (edge.game && !state.layers.game) return false;
  return edge.k === 'type' ? state.layers.type : state.layers[edge.k] !== false;
}

function buildNeighbors() {
  for (const card of state.cards.values()) {
    card.neighbors = new Set();
    card.depIn = new Set();
    card.depOut = new Set();
  }
  const link = (from, to) => {
    const source = state.cards.get(from);
    const target = state.cards.get(to);
    if (!source || !target || source === target) return;
    source.neighbors.add(target.id);
    target.neighbors.add(source.id);
    source.depOut.add(target.id);
    target.depIn.add(source.id);
  };
  for (const edge of [...state.edges, ...state.typeEdges]) {
    if (!edgeVisible(edge)) continue;
    for (const row of edgeLinks(edge)) link(row.s, row.t);
  }
}

/* ------------------------------------------------------------------- svg */

function svgEl(tag, attrs = {}) {
  const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
  for (const [key, value] of Object.entries(attrs)) node.setAttribute(key, value);
  return node;
}

const EDGE_COLORS = {
  preload: '#7f93b5',
  extends: '#e0b060',
  load: '#63c9d9',
  type: '#b58cff',
};

function renderEdges() {
  dom.edgeDefs.replaceChildren();
  dom.edges.style.width = `${state.bounds.w}px`;
  dom.edges.style.height = `${state.bounds.h}px`;
  for (const [kind, color] of Object.entries(EDGE_COLORS)) {
    const marker = svgEl('marker', {
      id: `arrow-${kind}`,
      viewBox: '0 0 7 7',
      refX: '6.4',
      refY: '3.5',
      markerWidth: '6',
      markerHeight: '6',
      orient: 'auto',
      markerUnits: 'strokeWidth',
    });
    const shape = svgEl('path', {
      d: kind === 'extends' ? 'M0.5,0.7 L6.4,3.5 L0.5,6.3 Z' : 'M0.4,0.6 L6.4,3.5 L0.4,6.4 Z',
      fill: kind === 'extends' ? 'none' : color,
      stroke: color,
      'stroke-width': kind === 'extends' ? '1' : '0',
    });
    marker.append(shape);
    dom.edgeDefs.append(marker);
  }
  dom.classEdges.replaceChildren();
  dom.classTypeEdges.replaceChildren();
  dom.edges.setAttribute('width', String(state.bounds.w));
  dom.edges.setAttribute('height', String(state.bounds.h));
  dom.edges.setAttribute('viewBox', `0 0 ${state.bounds.w} ${state.bounds.h}`);

  const drawEdge = (edge, isType) => {
    const marker = `arrow-${edge.k}`;
    const attrs = {
      d: edge.path,
      class: `edge ${isType ? 'type-edge ' : ''}${edge.k}${edge.static ? ' static' : ''}${edge.game ? ' game' : ''}`,
      'marker-end': `url(#${marker})`,
      'data-s': edge.s,
      'data-t': edge.t,
    };
    if (edge.both) attrs['marker-start'] = `url(#${marker})`;
    const path = svgEl('path', attrs);
    const title = svgEl('title');
    const sourceLabel = edge.member && edge.sm ? `${edge.s} :: ${edge.sm}` : edge.s;
    const targetLabel = edge.member && edge.tm ? `${edge.t} :: ${edge.tm}` : edge.t;
    const relation = edge.kinds && edge.kinds.length > 1 ? edge.kinds.join(' + ') : edge.k;
    const extras = [];
    if (edge.aliases && edge.aliases.length) extras.push(edge.aliases.join(', '));
    if (edge.roles && edge.roles.length) extras.push(edge.roles.join(', '));
    const suffix = extras.length ? `  [${extras.join('; ')}]` : '';
    title.textContent = `${sourceLabel} ${edge.both ? '↔' : '→'} ${targetLabel} · ${relation}${suffix}`;
    path.append(title);
    edge.el = path;
    (isType ? dom.classTypeEdges : dom.classEdges).append(path);
  };

  for (const edge of state.edges) drawEdge(edge, false);
  for (const edge of state.typeEdges) drawEdge(edge, true);
}

/* ------------------------------------------------------------------ html */

function elem(tag, className = '', text = '') {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text) node.textContent = text;
  return node;
}

function packageSelectionForGroup(group) {
  return {
    kind: 'group',
    key: group.key,
    label: group.label,
    sections: group.sections,
    x: group.x,
    y: group.y,
    w: group.w,
    h: group.h,
  };
}

function packageSelectionForSection(section) {
  return {
    kind: 'section',
    key: section.key,
    label: section.label,
    sections: [section],
    x: section.x,
    y: section.y,
    w: section.w,
    h: section.h,
  };
}

function packageSelectionCards(selection) {
  return new Set(selection.sections.flatMap((section) => section.cards.map((card) => card.id)));
}

function packageSelectionDirections(ids) {
  const incoming = new Set();
  const outgoing = new Set();
  for (const edge of [...state.edges, ...state.typeEdges]) {
    if (!edgeVisible(edge)) continue;
    for (const link of edgeLinks(edge)) {
      const fromInside = ids.has(link.s);
      const toInside = ids.has(link.t);
      if (fromInside && !toInside) outgoing.add(link.t);
      else if (toInside && !fromInside) incoming.add(link.s);
    }
  }
  return { incoming, outgoing };
}

function setPackageDirections(ids) {
  const { incoming, outgoing } = packageSelectionDirections(ids);
  state.selectedPackageIncoming = incoming;
  state.selectedPackageOutgoing = outgoing;
  state.selectedPackageNeighbors = new Set([...incoming, ...outgoing]);
}

function dependencyDirection(cardId, selectedId) {
  const selected = state.cards.get(selectedId);
  if (!selected) return '';
  const incoming = selected.depIn.has(cardId);
  const outgoing = selected.depOut.has(cardId);
  if (incoming && outgoing) return 'both';
  if (incoming) return 'in';
  if (outgoing) return 'out';
  return '';
}

function setCardDirection(node, direction) {
  if (!node) return;
  node.classList.toggle('dep-in', direction === 'in');
  node.classList.toggle('dep-out', direction === 'out');
  node.classList.toggle('dep-both', direction === 'both');
}

function cardDirection(card) {
  if (state.selectedPackage) {
    const incoming = state.selectedPackageIncoming.has(card.id);
    const outgoing = state.selectedPackageOutgoing.has(card.id);
    if (incoming && outgoing) return 'both';
    if (incoming) return 'in';
    if (outgoing) return 'out';
    return '';
  }
  if (!state.focus || !state.selected || state.selected === card.id) return '';
  return dependencyDirection(card.id, state.selected);
}

function refreshPackageSelection(selection) {
  if (!selection) return null;
  if (selection.kind === 'group') {
    const group = state.packageGroups.find((row) => row.key === selection.key);
    return group ? packageSelectionForGroup(group) : null;
  }
  const section = state.sectionMap.get(selection.key);
  return section ? packageSelectionForSection(section) : null;
}

function clearPackageSelection() {
  state.selectedPackage = null;
  state.selectedPackageCards = new Set();
  state.selectedPackageNeighbors = new Set();
  state.selectedPackageIncoming = new Set();
  state.selectedPackageOutgoing = new Set();
  for (const label of $$('.package-label, .section-label', dom.labels)) label.classList.remove('selected');
}

function selectPackage(selection) {
  state.selectedPackage = selection;
  state.selectedPackageCards = packageSelectionCards(selection);
  setPackageDirections(state.selectedPackageCards);
  state.selected = null;
  state.selectedMember = '';
  state.selectedSection = null;
  state.focus = true;
  setInspector(true);
  updateFitSectionButton();
  syncIdleEdges();
  renderVisible();
  highlightEdges(null);
  renderPackages();
  renderLabels();
  renderPackageInspector(selection);
  updateSidebarActive(null);
  scheduleHash();
}

function fitPackageSelection() {
  const selection = state.selectedPackage;
  if (!selection) return;
  fitBounds({ x: selection.x, y: selection.y, w: selection.w, h: selection.h }, 30);
  renderLabels();
}

function renderPackages() {
  for (const group of state.packageGroups) {
    if (!group.el) {
      group.el = elem('div', 'package-box');
      dom.packages.append(group.el);
    } else if (group.el.parentNode !== dom.packages) {
      dom.packages.append(group.el);
    }
    group.el.style.setProperty('--package-color', group.color);
    group.el.style.left = `${group.x}px`;
    group.el.style.top = `${group.y}px`;
    group.el.style.width = `${group.w}px`;
    group.el.style.height = `${group.h}px`;
  }
  renderResourceBox();
}

/* The free resource trees are not modules: one dashed box, no package selection. */
function renderResourceBox() {
  const box = state.resourceBox;
  if (!box) return;
  if (!box.el) {
    box.el = elem('div', 'package-box resource-box');
    const label = elem('div', 'resource-label');
    label.textContent = box.label;
    box.el.append(label);
    dom.packages.append(box.el);
  } else if (box.el.parentNode !== dom.packages) {
    dom.packages.append(box.el);
  }
  box.el.style.left = `${box.x}px`;
  box.el.style.top = `${box.y}px`;
  box.el.style.width = `${box.w}px`;
  box.el.style.height = `${box.h}px`;
}

function renderSections() {
  for (const section of state.sections) ensureSectionEl(section);
}

function ensureSectionEl(section) {
  if (!section.el) {
    const node = elem('div', 'section');
    node.dataset.key = section.key;
    node.dataset.kind = section.kind;
    node.style.setProperty('--group', section.color);
    const head = elem('div', 'section-head');
    head.addEventListener('click', (event) => {
      event.stopPropagation();
      selectPackage(packageSelectionForSection(section));
    });
    const title = elem('span', 'section-title', section.label);
    const sub = elem('span', 'section-sub');
    head.append(title);
    if (isComponentKey(section.key)) head.append(elem('span', 'component-tag', 'component'));
    head.append(sub);
    node.append(head);
    section.el = node;
    section.subEl = sub;
    dom.sections.append(node);
  }
  const files = section.cards.length;
  const members = section.cards.reduce((sum, card) => sum + card.file.member_count, 0);
  section.subEl.textContent = `${files} classes · ${members} declarations`;
  section.el.style.left = `${section.x}px`;
  section.el.style.top = `${section.y}px`;
  section.el.style.width = `${section.w}px`;
  section.el.style.height = `${section.h}px`;
  section.el.classList.toggle('selected', state.selectedSection === section.key);
}

function flagCountOf(file) {
  if (file.isolated) return 1;
  return (file.reach_in && file.reach_in.length ? 1 : 0)
    + (file.single_module && file.single_module.length ? 1 : 0);
}

function flagGlyphs(file) {
  if (file.isolated) return '💀';
  return `${file.reach_in && file.reach_in.length ? '❗' : ''}${file.single_module && file.single_module.length ? '⚠️' : ''}`;
}

function flagTitle(file) {
  const lines = [file.path];
  if (file.reach_in && file.reach_in.length) {
    lines.push(`reach-in from another package: ${file.reach_in.join(', ')}`);
  }
  if (file.single_module && file.single_module.length) {
    lines.push(`shared class reached from only one other module: ${file.single_module.join(', ')}`);
  }
  if (file.isolated) lines.push('no incoming or outgoing edges');
  return lines.join('\n');
}

function ensureClassEl(card) {
  if (card.el) return card.el;
  const node = elem('div', 'class-box');
  node.dataset.id = card.id;
  node.dataset.scope = card.file.scope;
  node.dataset.usage = String(card.file.usage || 0);
  node.title = flagTitle(card.file);
  node.style.setProperty('--group', groupColor(card.file.section));
  const head = elem('div', 'class-head');
  const name = elem('div', 'class-name');
  const nameWrap = elem('span', 'name-wrap', displayName(card.file));
  const flags = elem('span', 'class-flags');
  if (card.file.reach_in && card.file.reach_in.length) {
    const mark = elem('span', 'flag warn', '❗');
    mark.title = `reach-in from another package:\n${card.file.reach_in.join('\n')}`;
    flags.append(mark);
  }
  if (card.file.single_module && card.file.single_module.length) {
    const mark = elem('span', 'flag module', '⚠️');
    mark.title = `shared class reached from only one other module: ${card.file.single_module.join(', ')}`;
    flags.append(mark);
  }
  if (card.file.isolated) {
    const mark = elem('span', 'flag skull', '💀');
    mark.title = 'no incoming or outgoing edges';
    flags.append(mark);
  }
  const stereo = elem('span', 'stereo', card.file.stereotype);
  if (flags.childElementCount) name.append(nameWrap, flags, stereo);
  else name.append(nameWrap, stereo);
  const meta = elem('div', 'class-meta',
    `${card.file.section} · ${card.file.base ? 'extends ' + card.file.base + ' · ' : ''}${card.file.member_count} declarations`);
  const expand = elem('button', 'card-expand', state.expanded.has(card.id) ? '−' : '+');
  expand.type = 'button';
  expand.title = state.expanded.has(card.id) ? 'Collapse members' : 'Expand members and member links';
  expand.addEventListener('click', (event) => {
    event.stopPropagation();
    toggleExpanded(card.id);
  });
  head.append(name, meta, expand);
  card.expandEl = expand;
  const body = elem('div', 'class-body');
  node.append(head, body);
  card.el = node;
  card.bodyEl = body;
  card.mode = '';
  dom.classes.append(node);
  return node;
}

function updateEdgeVisibility(visibleSet) {
  markEdgesVisible(state.edges, visibleSet);
  markEdgesVisible(state.typeEdges, visibleSet);
}

function markEdgesVisible(edges, visibleSet) {
  for (const edge of edges) {
    const onScreen = edgeLinks(edge).some((link) => visibleSet.has(link.s) || visibleSet.has(link.t));
    if (edge.onScreen === onScreen) continue;
    edge.onScreen = onScreen;
    edge.el?.classList.toggle('offscreen', !onScreen);
  }
}

function renderVisible() {
  const width = dom.viewport.clientWidth;
  const height = dom.viewport.clientHeight;
  const z = state.cam.z;
  const margin = 360 / Math.max(0.05, z);
  const x0 = (-state.cam.x) / z - margin;
  const y0 = (-state.cam.y) / z - margin;
  const x1 = (width - state.cam.x) / z + margin;
  const y1 = (height - state.cam.y) / z + margin;

  for (const section of state.sections) {
    if (!section.el) ensureSectionEl(section);
    const visible = section.x < x1 && section.x + section.w > x0
      && section.y < y1 && section.y + section.h > y0;
    section.el.style.display = visible ? '' : 'none';
  }

  const visibleCards = [];
  for (const card of state.cards.values()) {
    if (!state.layers.basegame && isBaseCard(card)) continue;
    if (card.x < x1 && card.x + card.w > x0 && card.y < y1 && card.y + card.h > y0) {
      visibleCards.push(card);
    }
  }
  const visibleSet = new Set(visibleCards.map((card) => card.id));
  for (const [id, card] of state.cards) {
    if (!visibleSet.has(id) && card.el) {
      card.el.remove();
      card.el = null;
      card.mode = '';
    }
  }
  const packageMode = Boolean(state.selectedPackage);
  for (const card of visibleCards) {
    const expanded = state.expanded.has(card.id);
    const mode = expanded ? 'full' : 'names';
    const node = ensureClassEl(card);
    if (card.mode !== mode) {
      renderClassBody(card, mode);
      card.mode = mode;
    }
    if (card.expandEl) {
      card.expandEl.textContent = expanded ? '−' : '+';
      card.expandEl.title = expanded ? 'Collapse members' : 'Expand members and member links';
    }
    node.style.left = `${card.x}px`;
    node.style.top = `${card.y}px`;
    node.style.width = `${card.w}px`;
    node.style.height = `${card.h}px`;
    node.classList.toggle('names', mode === 'names');
    node.classList.toggle('expanded', expanded);
    node.classList.toggle('selected', state.selected === card.id);
    setCardDirection(node, cardDirection(card));
    node.classList.toggle('dim', packageMode
      ? !state.selectedPackageCards.has(card.id) && !state.selectedPackageNeighbors.has(card.id)
      : Boolean(state.focus && state.selected
        && state.selected !== card.id && !state.cards.get(state.selected)?.neighbors.has(card.id)));
  }
  updateEdgeVisibility(visibleSet);
}

function renderClassBody(card, mode) {
  if (!card.bodyEl) return;
  card.bodyEl.replaceChildren();
  if (mode === 'names') return;
  for (const row of card.rows) {
    if (row.kind === 'compartment') {
      const node = elem('div', 'compartment');
      node.style.paddingLeft = `${10 + (row.indent || 0)}px`;
      const label = elem('span', '', row.label);
      label.style.color = 'inherit';
      const count = elem('span', '', String(row.count));
      node.append(label, count);
      card.bodyEl.append(node);
      continue;
    }
    if (row.kind === 'empty') {
      card.bodyEl.append(elem('div', 'empty-row', row.text));
      continue;
    }
    const node = elem('div', 'm-row');
    node.dataset.kind = row.memberKind;
    node.dataset.key = row.key;
    node.dataset.line = String(row.line);
    node.style.paddingLeft = `${10 + (row.indent || 0)}px`;
    if (row.private) node.classList.add('private');
    if (row.depth) node.classList.add('inner');
    const badge = elem('span', 'badge', BADGES[row.memberKind] || '·');
    node.append(badge);
    if (row.exported) node.append(elem('span', 'export-mark', '@'));
    const text = elem('span', 'm-text', row.text);
    node.append(text);
    node.title = `${row.key} · line ${row.line}${row.doc ? '\n' + row.doc : ''}`;
    card.bodyEl.append(node);
  }
}

function placeLabel(boxes, baseX, baseY, estimate, width, height) {
  const offsets = [
    [0, 0], [0, 24], [0, 48], [0, 72], [0, -24], [0, -48],
    [72, 0], [-72, 0], [72, 24], [-72, 24], [144, 0], [-144, 0],
  ];
  for (const [dx, dy] of offsets) {
    const box = { x: baseX + dx, y: baseY + dy, w: estimate, h: 22 };
    if (box.x < 2 || box.x + box.w > width - 2 || box.y < 2 || box.y + box.h > height - 2) continue;
    if (boxes.some((other) => !(box.x + box.w < other.x || box.x > other.x + other.w
      || box.y + box.h < other.y || box.y > other.y + other.h))) {
      continue;
    }
    return box;
  }
  return null;
}

// A package name stays on screen at every zoom: it is centred in its box, sized
// from that box, and clamped only when a huge box would push it out of view.
function renderPackageLabels(width, height) {
  for (const group of state.packageGroups) {
    const sx = state.cam.x + group.x * state.cam.z;
    const sy = state.cam.y + group.y * state.cam.z;
    const sw = group.w * state.cam.z;
    const sh = group.h * state.cam.z;
    if (sx > width || sy > height || sx + sw < 0 || sy + sh < 0) continue;
    if (state.cam.z < CLASS_Z) {
      const overlay = elem('div', 'package-overlay');
      overlay.style.setProperty('--package-color', group.color);
      overlay.style.left = `${sx}px`;
      overlay.style.top = `${sy}px`;
      overlay.style.width = `${sw}px`;
      overlay.style.height = `${sh}px`;
      dom.labels.append(overlay);
    }
    const text = group.label + (isComponentKey(group.key) ? ' · component' : '');
    const maxSize = PHONE.matches ? 40 : 64;
    const size = Math.max(12, Math.min(maxSize, (sw * 0.75) / Math.max(4, text.length * 0.62), sh * 0.22));
    // Stay in the middle of the box, but never let a huge box push its name off screen.
    const halfW = (text.length * size * 0.62) / 2;
    const cx = Math.max(halfW + 10, Math.min(width - halfW - 10, sx + sw / 2));
    const cy = Math.max(size * 0.7 + 8, Math.min(height - size * 0.7 - 8, sy + sh / 2));
    const label = elem('button', 'package-label');
    label.type = 'button';
    label.textContent = text;
    label.style.setProperty('--package-color', group.color);
    label.style.left = `${cx}px`;
    label.style.top = `${cy}px`;
    label.style.fontSize = `${size}px`;
    label.classList.toggle('selected', state.selectedPackage?.kind === 'group' && state.selectedPackage.key === group.key);
    label.addEventListener('click', (event) => {
      event.stopPropagation();
      selectPackage(packageSelectionForGroup(group));
    });
    dom.labels.append(label);
  }
}

function renderLabels() {
  dom.labels.replaceChildren();
  const width = dom.viewport.clientWidth;
  const height = dom.viewport.clientHeight;
  const boxes = [];
  renderPackageLabels(width, height);
  if (state.cam.z >= LABEL_Z) return;

  const sections = state.sections.slice().sort((a, b) => a.order - b.order);
  for (const section of sections) {
    if (state.cam.z < CLASS_Z && section.packageKey) continue;
    const sx = state.cam.x + section.x * state.cam.z;
    const sy = state.cam.y + section.y * state.cam.z;
    const sw = Math.max(2, section.w * state.cam.z);
    const sh = Math.max(2, section.h * state.cam.z);
    if (sx > width || sy > height || sx + sw < 0 || sy + sh < 0) continue;

    if (state.cam.z < CLASS_Z) {
      const overview = elem('div', 'overview-section');
      overview.style.setProperty('--group', section.color);
      overview.style.left = `${sx}px`;
      overview.style.top = `${sy}px`;
      overview.style.width = `${sw}px`;
      overview.style.height = `${sh}px`;
      if (state.focus && state.selectedSection && state.selectedSection !== section.key) {
        overview.style.opacity = '0.22';
      }
      dom.labels.append(overview);
    }

    const baseX = Math.max(4, Math.min(width - 150, sx + 6));
    const baseY = Math.max(4, Math.min(height - 26, sy + 6));
    const component = isComponentKey(section.key);
    const estimate = Math.max(90, (section.label.length + (component ? 12 : 0)) * 6.5 + 34);
    const placed = placeLabel(boxes, baseX, baseY, estimate, width, height);
    if (!placed) continue;
    boxes.push(placed);
    const label = elem('button', 'section-label');
    label.style.setProperty('--group', section.color);
    label.style.left = `${placed.x}px`;
    label.style.top = `${placed.y}px`;
    const title = elem('span', '', section.label);
    const count = elem('span', 'lbl-count', `${section.cards.length}`);
    label.append(title, count);
    if (component) label.append(elem('span', 'component-tag', 'component'));
    label.title = `${section.label} · ${section.cards.length} classes`;
    if (state.selectedPackage?.kind === 'section' && state.selectedPackage.key === section.key) {
      label.classList.add('selected');
    }
    if (state.focus && state.selectedSection && state.selectedSection !== section.key) {
      label.classList.add('dim');
    }
    label.addEventListener('click', (event) => {
      event.stopPropagation();
      selectPackage(packageSelectionForSection(section));
    });
    dom.labels.append(label);
  }
}

/* --------------------------------------------------------------- camera */

function renderGuides() {
  dom.guides.replaceChildren();
  const z = state.cam.z;
  const width = dom.viewport.clientWidth;
  const height = dom.viewport.clientHeight;
  for (const line of state.zoneLines) {
    if (line.vertical) {
      const x = state.cam.x + line.x * z;
      const y = state.cam.y + line.y * z;
      const h = line.w * z;
      const top = Math.max(0, y);
      const bottom = Math.min(height, y + h);
      if (bottom <= top || x < -1 || x > width + 1) continue;
      const node = elem('div', 'zone-line vertical');
      node.style.left = `${x}px`;
      node.style.top = `${top}px`;
      node.style.height = `${bottom - top}px`;
      dom.guides.append(node);
      continue;
    }
    const x = state.cam.x + line.x * z;
    const y = state.cam.y + line.y * z;
    const w = line.w * z;
    const left = Math.max(0, x);
    const right = Math.min(width, x + w);
    if (right <= left || y < -1 || y > height + 1) continue;
    const node = elem('div', 'zone-line');
    node.style.left = `${left}px`;
    node.style.top = `${y}px`;
    node.style.width = `${right - left}px`;
    dom.guides.append(node);
  }
}

function applyCamera() {
  dom.world.style.transform = `translate(${state.cam.x}px, ${state.cam.y}px) scale(${state.cam.z})`;
  dom.edges.style.setProperty('--edge-scale', String(1 / state.cam.z));
  updateGrid();
  const lod = state.cam.z < CLASS_Z ? 'section' : state.cam.z < FULL_Z ? 'class' : 'full';
  document.body.dataset.lod = lod;
  dom.zoomLabel.textContent = `${Math.round(state.cam.z * 100)}%`;
  renderVisible();
  renderGuides();
  renderLabels();
  renderMinimap();
  scheduleHash();
}

let renderQueued = false;
function scheduleRender() {
  if (renderQueued) return;
  renderQueued = true;
  requestAnimationFrame(() => {
    renderQueued = false;
    applyCamera();
  });
}

function updateGrid() {
  const z = state.cam.z;
  let step = 32;
  while (step * z < 18) step *= 2;
  while (step * z > 64) step /= 2;
  const size = step * z;
  const x = ((state.cam.x % size) + size) % size;
  const y = ((state.cam.y % size) + size) % size;
  dom.grid.style.backgroundImage = 'radial-gradient(circle, rgba(255,255,255,.11) 1px, transparent 1.2px)';
  dom.grid.style.backgroundSize = `${size}px ${size}px`;
  dom.grid.style.backgroundPosition = `${x}px ${y}px`;
}

function screenCenterWorld() {
  const width = dom.viewport.clientWidth;
  const height = dom.viewport.clientHeight;
  return {
    x: (width / 2 - state.cam.x) / state.cam.z,
    y: (height / 2 - state.cam.y) / state.cam.z,
  };
}

function centerWorld(x, y, z = state.cam.z) {
  const width = dom.viewport.clientWidth;
  const height = dom.viewport.clientHeight;
  state.cam.z = clamp(z, 0.015, 4);
  state.cam.x = width / 2 - x * state.cam.z;
  state.cam.y = height / 2 - y * state.cam.z;
  applyCamera();
}

function fitBounds(bounds, padding = 70) {
  const width = Math.max(200, dom.viewport.clientWidth);
  const height = Math.max(200, dom.viewport.clientHeight);
  const z = Math.min((width - padding * 2) / Math.max(1, bounds.w),
    (height - padding * 2) / Math.max(1, bounds.h));
  state.cam.z = clamp(z, 0.015, 2.6);
  state.cam.x = (width - bounds.w * state.cam.z) / 2 - bounds.x * state.cam.z;
  state.cam.y = (height - bounds.h * state.cam.z) / 2 - bounds.y * state.cam.z;
  applyCamera();
}

function fitAll() {
  state.selectedSection = null;
  for (const section of state.sections) section.el?.classList.remove('selected');
  updateFitSectionButton();
  fitBounds({ x: 0, y: 0, w: state.bounds.w, h: state.bounds.h }, 40);
  renderLabels();
}

function fitSection(key) {
  const section = state.sectionMap.get(key);
  if (!section) return;
  state.selectedSection = key;
  for (const row of state.sections) {
    row.el?.classList.toggle('selected', row.key === key);
  }
  updateFitSectionButton();
  fitBounds({ x: section.x, y: section.y, w: section.w, h: section.h }, 30);
  renderLabels();
}

function fitClass(id, minZoom = 0.55, allRows = false) {
  const card = state.cards.get(id);
  if (!card) return;
  const height = allRows ? card.h : Math.min(card.h, HEADER_H + 15 * ROW_H);
  const z = clamp(Math.min(
    (dom.viewport.clientWidth - 120) / Math.max(300, card.w),
    (dom.viewport.clientHeight - 120) / Math.max(180, height),
  ), minZoom, 1.2);
  centerWorld(card.x + card.w / 2, card.y + height / 2, z);
}

function toggleExpanded(id) {
  const card = state.cards.get(id);
  if (!card) return;
  const expanding = !state.expanded.has(id);
  if (expanding) state.expanded.add(id);
  else state.expanded.delete(id);
  applyCardDetail(card);
  relayoutMap();
  if (expanding) {
    selectFile(id, { zoom: false, quiet: true });
    fitClass(id, 0.22, true);
  }
  renderVisible();
}

function zoomAt(clientX, clientY, factor) {
  const rect = dom.viewport.getBoundingClientRect();
  const x = clientX - rect.left;
  const y = clientY - rect.top;
  const worldX = (x - state.cam.x) / state.cam.z;
  const worldY = (y - state.cam.y) / state.cam.z;
  state.cam.z = clamp(state.cam.z * factor, 0.015, 4);
  state.cam.x = x - worldX * state.cam.z;
  state.cam.y = y - worldY * state.cam.z;
  scheduleRender();
}

function updateFitSectionButton() {
  dom.fitSection.disabled = !state.selectedSection;
}

function clamp(value, min, max) {
  return Math.min(max, Math.max(min, value));
}

/* ------------------------------------------------------------- selection */

function setInspector(open) {
  state.inspectorOpen = open;
  dom.inspector.classList.toggle('collapsed', !open);
  dom.inspectorToggle?.classList.toggle('on', open);
  if (state.initialized) scheduleRender();
}

function setSidebarDrawer(open) {
  const show = Boolean(open && PHONE.matches);
  dom.sidebar.classList.toggle('open', show);
  dom.sidebarScrim.hidden = !show;
}

function closeSidebarDrawer() {
  if (PHONE.matches) setSidebarDrawer(false);
}

function syncIdleEdges() {
  document.body.classList.toggle('hide-idle-edges',
    state.layers.edgesOnSelection && !state.selected && !state.selectedPackage);
}

function selectFile(id, options = {}) {
  const card = state.cards.get(id);
  if (!card) return;
  closeSidebarDrawer();
  clearPackageSelection();
  setInspector(true);
  state.selected = id;
  state.selectedMember = options.member || '';
  state.selectedSection = card.file.section;
  state.focus = options.focus === undefined ? true : options.focus;
  for (const other of state.cards.values()) {
    other.el?.classList.toggle('selected', other.id === id);
    setCardDirection(other.el, cardDirection(other));
    other.el?.classList.toggle('dim', Boolean(state.focus && id !== other.id
      && !card.neighbors.has(other.id)));
  }
  updateFitSectionButton();
  syncIdleEdges();
  highlightEdges(id);
  renderInspector(card.file);
  updateSidebarActive(id);
  if (options.reveal) revealMember(id, options.member || '');
  if (options.center) fitClass(id);
  scheduleHash();
}

function clearSelection() {
  clearPackageSelection();
  state.selected = null;
  state.selectedMember = '';
  state.selectedSection = null;
  state.focus = false;
  for (const card of state.cards.values()) {
    card.el?.classList.remove('selected', 'dep-in', 'dep-out', 'dep-both', 'dim');
  }
  for (const section of state.sections) section.el?.classList.remove('selected');
  for (const edge of [...state.edges, ...state.typeEdges]) {
    edge.el?.classList.remove('hot', 'dim', 'hidden', 'dep-in', 'dep-out', 'dep-both');
  }
  showInspectorEmpty();
  setInspector(false);
  syncIdleEdges();
  updateSidebarActive(null);
  updateFitSectionButton();
  scheduleHash();
  renderLabels();
}

function revealSelection(id, member = '') {
  if (!state.cards.has(id)) {
    toast(`class not found: ${id}`, true);
    return;
  }
  if (member) expandCard(id);
  selectFile(id, { member, reveal: Boolean(member) });
  if (!member) fitClass(id);
}

function expandCard(id) {
  const card = state.cards.get(id);
  if (!card || state.expanded.has(id)) return;
  state.expanded.add(id);
  applyCardDetail(card);
  relayoutMap();
}

function revealMember(id, memberPath) {
  const card = state.cards.get(id);
  if (!card || !memberPath) return;
  const index = card.rowByKey.get(memberPath);
  if (index === undefined) return;
  state.selectedMember = memberPath;
  const y = card.y + HEADER_H + index * ROW_H + ROW_H / 2;
  const z = Math.max(state.cam.z, 0.95);
  centerWorld(card.x + card.w / 2, y, z);
  requestAnimationFrame(() => {
    const node = card.el?.querySelector(`[data-key="${cssEscape(memberPath)}"]`);
    if (!node) return;
    node.classList.add('flash');
    setTimeout(() => node.classList.remove('flash'), 1800);
  });
  scheduleHash();
}

function cssEscape(text) {
  if (window.CSS && CSS.escape) return CSS.escape(text);
  return text.replace(/["\\]/g, '\\$&');
}

function edgeDirection(edge, id) {
  let incoming = false;
  let outgoing = false;
  if (state.selectedPackage) {
    const ids = state.selectedPackageCards;
    for (const link of edgeLinks(edge)) {
      const fromInside = ids.has(link.s);
      const toInside = ids.has(link.t);
      if (fromInside && !toInside) outgoing = true;
      else if (toInside && !fromInside) incoming = true;
    }
  } else if (id) {
    for (const link of edgeLinks(edge)) {
      if (link.s === id) outgoing = true;
      if (link.t === id) incoming = true;
    }
  }
  if (incoming && outgoing) return 'both';
  if (incoming) return 'in';
  if (outgoing) return 'out';
  return '';
}

function setEdgeDirection(edge, direction) {
  if (!edge.el) return;
  edge.el.classList.toggle('dep-in', direction === 'in');
  edge.el.classList.toggle('dep-out', direction === 'out');
  edge.el.classList.toggle('dep-both', direction === 'both');
}

function highlightEdges(id) {
  if (state.selectedPackage) {
    const ids = state.selectedPackageCards;
    for (const edge of [...state.edges, ...state.typeEdges]) {
      const touches = edgeLinks(edge).some((link) => ids.has(link.s) || ids.has(link.t));
      edge.el?.classList.toggle('hot', touches);
      edge.el?.classList.toggle('hidden', !touches);
      edge.el?.classList.remove('dim');
      setEdgeDirection(edge, touches ? edgeDirection(edge, id) : '');
    }
    return;
  }
  const focused = Boolean(id && state.focus);
  for (const edge of [...state.edges, ...state.typeEdges]) {
    const touches = Boolean(id) && edgeLinks(edge).some((link) => link.s === id || link.t === id);
    edge.el?.classList.toggle('hot', touches);
    edge.el?.classList.toggle('hidden', focused && !touches);
    edge.el?.classList.remove('dim');
    setEdgeDirection(edge, touches ? edgeDirection(edge, id) : '');
  }
}

/* --------------------------------------------------------------- search */

function buildSearchIndex() {
  const index = [];
  for (const card of state.cards.values()) {
    const file = card.file;
    index.push({
      type: 'class',
      file: file.id,
      member: '',
      line: 0,
      name: displayName(file),
      text: displayName(file).toLowerCase(),
      path: file.path,
      flag: flagGlyphs(file),
    });
    const walk = (members, prefix) => {
      for (const member of members) {
        const path = prefix + member.n;
        index.push({
          type: member.k,
          file: file.id,
          member: path,
          line: member.line || 0,
          name: member.n,
          text: `${member.n} ${displayName(file)} ${path}`.toLowerCase(),
          path: file.path,
        });
        if (member.members && member.members.length) walk(member.members, path + '.');
      }
    };
    walk(file.members || [], '');
  }
  state.search = index;
}

function runSearch() {
  const query = dom.search.value.trim().toLowerCase();
  state.searchSel = -1;
  if (!query) {
    dom.searchResults.hidden = true;
    dom.searchResults.replaceChildren();
    return;
  }
  const ranked = [];
  for (const item of state.search) {
    const at = item.text.indexOf(query);
    if (at < 0) continue;
    let score = at;
    if (item.name.toLowerCase().startsWith(query)) score -= 100;
    if (item.type === 'class') score -= 20;
    ranked.push({ item, score });
  }
  ranked.sort((a, b) => a.score - b.score || a.item.text.localeCompare(b.item.text));
  const rows = ranked.slice(0, 50).map((row) => row.item);
  dom.searchResults.replaceChildren();
  rows.forEach((item, index) => {
    const button = elem('button', 'result');
    button.dataset.index = String(index);
    button.dataset.file = item.file;
    button.dataset.member = item.member || '';
    const resultKind = item.type === 'class' ? (item.flag || 'K') : ({ func: 'M', var: 'F', const: 'C', signal: 'S', enum: 'E', class: 'K' }[item.type] || '·');
    const kind = elem('span', 'r-kind', resultKind);
    const name = elem('span', 'r-name', item.type === 'class' ? item.name : `${item.file.split('/').pop().replace('.gd', '')}.${item.name}`);
    const path = elem('span', 'r-path', item.type === 'class' ? item.path : `line ${item.line}`);
    button.append(kind, name, path);
    button.addEventListener('click', () => chooseSearch(index));
    button.addEventListener('pointerenter', () => {
      state.searchSel = index;
      updateSearchSel();
    });
    dom.searchResults.append(button);
  });
  dom.searchResults.hidden = rows.length === 0;
}

function updateSearchSel() {
  $$('.result', dom.searchResults).forEach((node, index) => {
    node.classList.toggle('on', index === state.searchSel);
  });
}

function chooseSearch(index) {
  const node = $$('.result', dom.searchResults)[index];
  if (!node) return;
  dom.searchResults.hidden = true;
  dom.search.value = '';
  revealSelection(node.dataset.file, node.dataset.member || '');
  dom.viewport.focus();
}

/* ------------------------------------------------------------- inspector */

function repoPath(file) {
  return file && file.path ? file.path : '';
}

async function copyText(text, message) {
  let copied = false;
  try {
    await navigator.clipboard.writeText(text);
    copied = true;
  } catch {
    const area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.left = '-9999px';
    document.body.append(area);
    area.select();
    try { copied = document.execCommand('copy'); } catch { copied = false; }
    area.remove();
  }
  toast(copied ? message : 'copy failed');
}

function copySelected(mode) {
  const card = state.selected ? state.cards.get(state.selected) : null;
  if (!card) return;
  if (mode === 'connections') {
    copyText(connectionText(card.file), `copied ${card.file.path} + links`);
  } else {
    copyText(repoPath(card.file), `copied ${card.file.path}`);
  }
}

function connectionText(file) {
  const outgoing = new Map();
  const incoming = new Map();
  const collect = (map, edge, id) => {
    const key = `${edge.k}|${id}`;
    let row = map.get(key);
    if (!row) {
      row = { kind: edge.k, id, aliases: new Set(), roles: new Set(), count: 0 };
      map.set(key, row);
    }
    row.count += edge.count || 1;
    for (const alias of edge.aliases || []) row.aliases.add(alias);
    for (const role of edge.roles || []) row.roles.add(role);
  };
  for (const edge of state.graph.edges) {
    if (edge.s === file.id) collect(outgoing, edge, edge.t);
    if (edge.t === file.id) collect(incoming, edge, edge.s);
  }
  for (const edge of state.graph.type_edges) {
    if (edge.s === file.id) collect(outgoing, edge, edge.t);
    if (edge.t === file.id) collect(incoming, edge, edge.s);
  }
  const lines = [
    repoPath(file),
    `section: ${file.section}`,
    ...(file.base ? [`extends: ${file.base}`] : []),
    `members: ${file.member_count}`,
  ];
  const warnings = [];
  if (file.reach_in && file.reach_in.length) warnings.push(`reach-in from ${file.reach_in.length} ${file.reach_in.length === 1 ? 'class' : 'classes'}`);
  if (file.single_module && file.single_module.length) warnings.push(`shared single-module use: ${file.single_module.join(', ')}`);
  if (file.isolated) warnings.push('no incoming or outgoing edges');
  if (warnings.length) lines.push(`warnings: ${warnings.join('; ')}`);
  const emit = (title, map) => {
    if (map.size === 0) return;
    lines.push('', `${title} (${map.size}):`);
    const rows = [...map.values()].sort((a, b) => a.id.localeCompare(b.id));
    for (const row of rows) {
      const target = state.cards.get(row.id)?.file;
      const details = row.kind;
      const extras = [];
      if (row.aliases.size) extras.push(`aliases: ${[...row.aliases].sort().join(', ')}`);
      if (row.roles.size) extras.push(`roles: ${[...row.roles].sort().join(', ')}`);
      const suffix = extras.length ? `; ${extras.join('; ')}` : '';
      lines.push(`- ${target ? repoPath(target) : row.id}  (${details}${suffix})`);
    }
  };
  emit('depends on', outgoing);
  emit('used by', incoming);
  return lines.join('\n');
}

function showInspectorEmpty() {
  dom.inspectorEmpty.hidden = false;
  dom.inspectorContent.hidden = true;
}

function renderInspector(file) {
  dom.inspectorEmpty.hidden = true;
  dom.inspectorContent.hidden = false;
  const root = dom.inspectorContent;
  root.replaceChildren();

  const head = elem('div', 'insp-head');
  const title = elem('div', 'insp-title');
  title.append(elem('span', '', file.label), elem('span', 'stereo', file.stereotype));
  head.append(title);
  head.append(elem('div', 'insp-path', file.path));
  if (file.base) head.append(elem('div', 'insp-base', `extends ${file.base}`));
  if (Number.isFinite(file.loc)) {
    const loc = elem('div', 'insp-base', `${file.loc} code lines at HEAD`);
    loc.title = 'code lines at the commit the report read; blank lines and comments excluded';
    head.append(loc);
  }
  root.append(head);

  if (file.reach_in && file.reach_in.length) {
    const count = file.reach_in.length;
    const row = elem('div', 'insp-flag warn',
      `❗ reach-in from ${count} ${count === 1 ? 'class' : 'classes'} in ${count === 1 ? 'another package' : 'other packages'}`);
    row.title = file.reach_in.join('\n');
    root.append(row);
  }
  if (file.single_module && file.single_module.length) {
    root.append(elem('div', 'insp-flag module',
      `⚠️ shared class reached from only one other module: ${file.single_module.join(', ')}`));
  }
  if (file.isolated) {
    root.append(elem('div', 'insp-flag skull', '💀 no incoming or outgoing edges'));
  }

  const actions = elem('div', 'insp-actions');
  const fit = elem('button', '', 'fit class');
  fit.addEventListener('click', () => fitClass(file.id));
  const focus = elem('button', '', state.focus ? 'focus: on' : 'focus neighbours');
  focus.addEventListener('click', () => {
    state.focus = !state.focus;
    for (const card of state.cards.values()) {
      setCardDirection(card.el, cardDirection(card));
      card.el?.classList.toggle('dim', Boolean(state.focus && state.selected
        && card.id !== state.selected && !state.cards.get(state.selected)?.neighbors.has(card.id)));
    }
    highlightEdges(state.selected);
    renderLabels();
    renderInspector(file);
  });
  const copyPath = elem('button', '', 'copy path');
  copyPath.title = 'Copy the repo-relative path (Ctrl+C)';
  copyPath.addEventListener('click', () => copySelected('path'));
  const copyLinks = elem('button', '', 'copy + links');
  copyLinks.title = 'Copy the path and its connections (Ctrl+Shift+C)';
  copyLinks.addEventListener('click', () => copySelected('connections'));
  actions.append(fit, focus, copyPath, copyLinks);
  if (file.doc) {
    const doc = elem('button', '', 'doc');
    doc.addEventListener('click', () => openDoc(file.doc));
    actions.append(doc);
  }
  root.append(actions);

  const stats = elem('div', 'insp-stats');
  const outgoingCount = [...state.edges, ...state.typeEdges].reduce(
    (count, edge) => count + edgeLinks(edge).filter((link) => link.s === file.id).length, 0);
  for (const [value, label] of [
    [String(file.member_count), 'members'],
    [String(file.lines), 'lines'],
    [String(outgoingCount), 'out'],
    [String(file.usage || 0), 'used by'],
  ]) {
    const cell = elem('div', 'insp-stat');
    cell.append(elem('b', '', value), elem('span', '', label));
    stats.append(cell);
  }
  root.append(stats);
  if (file.extends) root.append(elem('div', 'insp-path', `raw base: ${file.extends}`));

  const outgoing = new Map();
  const incoming = new Map();
  const collect = (map, edge, id) => {
    const key = `${edge.k}|${id}`;
    const row = map.get(key) || { kind: edge.k, target: id, count: 0 };
    row.count += edge.count || 1;
    map.set(key, row);
  };
  for (const edge of [...state.edges, ...state.typeEdges]) {
    for (const link of edgeLinks(edge)) {
      if (link.s === file.id) collect(outgoing, edge, link.t);
      if (link.t === file.id) collect(incoming, edge, link.s);
    }
  }
  if (outgoing.size) {
    root.append(elem('div', 'insp-kicker', 'depends on'));
    root.append(dependencyList(outgoing));
  }
  if (incoming.size) {
    root.append(elem('div', 'insp-kicker', 'used by'));
    root.append(dependencyList(incoming));
  }
  if (file.warnings && file.warnings.length) {
    root.append(elem('div', 'insp-kicker', 'outline warnings'));
    for (const warning of file.warnings) root.append(elem('div', 'warn', warning));
  }
  root.append(elem('div', 'insp-kicker', 'members'));
  const outline = elem('div', 'member-outline');
  addOutlineRows(file.members || [], '', 0, outline, file.id);
  root.append(outline);
}

function renderPackageInspector(selection) {
  dom.inspectorEmpty.hidden = true;
  dom.inspectorContent.hidden = false;
  const root = dom.inspectorContent;
  root.replaceChildren();
  const cards = selection.sections.flatMap((section) => section.cards);
  const declarations = cards.reduce((sum, card) => sum + card.file.member_count, 0);

  const head = elem('div', 'insp-head');
  const title = elem('div', 'insp-title');
  const component = isComponentKey(selection.key);
  title.append(
    elem('span', '', selection.label),
    elem('span', 'stereo', component ? 'component' : selection.kind === 'group' ? 'package group' : 'package'),
  );
  head.append(title);
  head.append(elem('div', 'insp-path', selection.key));
  root.append(head);

  const actions = elem('div', 'insp-actions');
  const fit = elem('button', '', 'fit package');
  fit.addEventListener('click', fitPackageSelection);
  const clear = elem('button', '', 'clear');
  clear.addEventListener('click', clearSelection);
  actions.append(fit, clear);
  root.append(actions);

  const stats = elem('div', 'insp-stats');
  for (const [value, label] of [
    [String(selection.sections.length), 'packages'],
    [String(cards.length), 'classes'],
    [String(declarations), 'members'],
  ]) {
    const cell = elem('div', 'insp-stat');
    cell.append(elem('b', '', value), elem('span', '', label));
    stats.append(cell);
  }
  root.append(stats);

  root.append(elem('div', 'insp-kicker', 'classes'));
  const list = elem('div', 'member-outline');
  for (const card of cards.slice().sort((a, b) => a.file.path.localeCompare(b.file.path))) {
    const row = elem('button', 'outline-row');
    row.append(
      elem('span', 'badge class', 'K'),
      elem('span', '', displayName(card.file)),
    );
    row.addEventListener('click', () => revealSelection(card.id));
    list.append(row);
  }
  root.append(list);
}

function dependencyList(map) {
  const list = elem('div', 'dep-list');
  const rows = [...map.values()].sort((a, b) => a.target.localeCompare(b.target));
  for (const row of rows) {
    const button = elem('button', 'dep-row');
    button.append(
      elem('span', 'dep-kind', row.kind),
      elem('span', 'dep-target', row.target),
      elem('span', 'dep-count', String(row.count)),
    );
    button.addEventListener('click', () => revealSelection(row.target));
    list.append(button);
  }
  return list;
}

function addOutlineRows(members, prefix, depth, parent, fileId) {
  for (const kind of ['signal', 'enum', 'const', 'var', 'func', 'class']) {
    const subset = members.filter((member) => member.k === kind);
    for (const member of subset) {
      const path = prefix + member.n;
      const row = elem('button', `outline-row${member.priv || member.n.startsWith('_') ? ' private' : ''}`);
      row.style.paddingLeft = `${4 + depth * 12}px`;
      row.append(
        elem('span', `badge ${kind}`, BADGES[kind] || '·'),
        elem('span', '', `${member.sig || member.n}`),
        elem('span', 'line', String(member.line || '')),
      );
      row.addEventListener('click', () => {
        revealSelection(fileId, path);
      });
      parent.append(row);
      if (member.members && member.members.length) {
        addOutlineRows(member.members, path + '.', depth + 1, parent, fileId);
      }
    }
  }
}

async function openDoc(path) {
  try {
    // A static dump has no doc endpoint; the toast reports it and the map keeps working.
    const response = await fetch(`/api/doc?path=${encodeURIComponent(path)}`);
    if (!response.ok) throw new Error(await response.text());
    dom.docTitle.textContent = path;
    dom.docText.textContent = await response.text();
    dom.docModal.hidden = false;
  } catch (error) {
    toast(`doc unavailable: ${error.message || error}`, true);
  }
}

/* --------------------------------------------------------------- sidebar */

function sectionSidebarGroup(section, allowFit = true) {
  const group = elem('div', 'section-group');
  group.dataset.key = section.key;
  const row = elem('button', 'section-row');
  row.style.setProperty('--group', section.color);
  const dot = elem('span', 'section-dot');
  const name = elem('span', 'section-name', section.label);
  const count = elem('span', 'section-count', `${section.cards.length}`);
  row.append(dot, name, count);
  const classes = elem('div', 'section-classes');
  for (const card of section.cards) {
    const glyphs = flagGlyphs(card.file);
    const tags = glyphs ? glyphs + ' ' : '';
    const link = elem('button', 'class-link', tags + displayName(card.file));
    link.dataset.id = card.id;
    link.title = flagTitle(card.file);
    link.addEventListener('click', (event) => {
      event.stopPropagation();
      revealSelection(card.id);
    });
    classes.append(link);
  }
  row.addEventListener('click', () => {
    group.classList.toggle('open');
  });
  group.append(row, classes);
  return group;
}

function renderSidebar() {
  dom.sideTitle.textContent = 'packages';
  dom.sectionList.replaceChildren();
  const items = [
    ...state.packageGroups,
    ...state.sections.filter((section) => !section.packageKey),
  ].sort((a, b) => (a.order ?? 0) - (b.order ?? 0));
  for (const item of items) {
    if (item.sections) {
      const group = elem('div', 'package-group open');
      const row = elem('button', 'package-row');
      row.dataset.key = item.key;
      row.style.setProperty('--package-color', item.color);
      const count = item.sections.reduce((sum, section) => sum + section.cards.length, 0);
      row.append(
        elem('span', 'package-name', `${item.label} · ${item.sections.length} packages`),
        elem('span', 'package-count', String(count)),
      );
      row.addEventListener('click', () => group.classList.toggle('open'));
      group.append(row);
      for (const section of item.sections.slice().sort((a, b) => a.order - b.order)) {
        group.append(sectionSidebarGroup(section, false));
      }
      dom.sectionList.append(group);
    } else {
      dom.sectionList.append(sectionSidebarGroup(item, false));
    }
  }
  updateSidebarActive(state.selected);
}

function updateSidebarActive(id) {
  for (const link of $$('.class-link', dom.sectionList)) {
    link.classList.toggle('active', link.dataset.id === id);
  }
  for (const row of $$('.package-row', dom.sectionList)) {
    row.classList.toggle('active', Boolean(state.selectedPackage?.kind === 'group'
      && state.selectedPackage.key === row.dataset.key));
  }
  for (const row of $$('.section-row', dom.sectionList)) {
    const group = row.closest('.section-group');
    const key = group?.dataset.key;
    const section = key ? state.sectionMap.get(key) : null;
    const inPackage = Boolean(state.selectedPackage
      && state.selectedPackage.sections.some((entry) => entry.key === key));
    row.classList.toggle('active', Boolean(id && section?.cards.some((card) => card.id === id)) || inPackage);
  }
}

/* --------------------------------------------------------------- stats */

function renderStats() {
  const stats = state.graph?.stats;
  if (!stats) return;
  dom.stats.textContent = `${stats.files} files · ${stats.members} members · ${stats.edges} edges · ${stats.type_edges} types · ${state.graph.commit || '?'}`;
  dom.stats.title = `scope ${state.scope} · ${stats.modules} modules · ${stats.components} components · ${stats.reach_in} reach-ins · ${stats.single_module} single-module · ${stats.isolated} isolated · scanned in ${state.graph.scan_ms} ms · ${state.graph.warnings.length} outline warnings · bounds ${Math.round(state.bounds.w)}×${Math.round(state.bounds.h)}`;
}

function updateScopeButtons() {
  for (const button of $$('[data-scope]')) {
    button.classList.toggle('on', button.dataset.scope === state.scope);
  }
}

function rebuildLayoutDom() {
  dom.classes.replaceChildren();
  for (const card of state.cards.values()) {
    card.el = null;
    card.mode = '';
  }
  for (const section of state.sections) section.el = null;
  for (const group of state.packageGroups) group.el = null;
  dom.packages.replaceChildren();
  dom.sections.replaceChildren();
  dom.labels.replaceChildren();
}

function relayoutMap(options = {}) {
  const selected = state.selected;
  const focus = state.focus;
  const packageSelection = state.selectedPackage;
  rebuildLayoutDom();
  layoutMap();
  if (packageSelection) {
    state.selectedPackage = refreshPackageSelection(packageSelection);
    state.selectedPackageCards = state.selectedPackage ? packageSelectionCards(state.selectedPackage) : new Set();
    if (state.selectedPackage) setPackageDirections(state.selectedPackageCards);
    else {
      state.selectedPackageNeighbors = new Set();
      state.selectedPackageIncoming = new Set();
      state.selectedPackageOutgoing = new Set();
    }
  }
  renderPackages();
  renderSections();
  renderEdges();
  renderSidebar();
  renderStats();
  if (selected && state.cards.has(selected)) {
    selectFile(selected, { zoom: false, quiet: true, focus });
    if (options.fit) fitClass(selected);
  } else if (state.selectedPackage) {
    renderPackageInspector(state.selectedPackage);
    updateSidebarActive(null);
    if (options.fit) fitPackageSelection();
  } else if (options.fit) {
    fitAll();
  }
  applyLayers();
  applyCamera();
  scheduleHash();
}

function setLoading(on, text = '') {
  dom.loading.hidden = !on;
  if (text) dom.loadingText.textContent = text;
}

let toastTimer = 0;
function toast(text, bad = false) {
  dom.toast.textContent = text;
  dom.toast.classList.toggle('bad', bad);
  dom.toast.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => dom.toast.classList.remove('show'), 3200);
}

/* --------------------------------------------------------------- minimap */

function renderMinimap() {
  const svg = dom.minimapSvg;
  svg.replaceChildren();
  const bounds = state.bounds;
  svg.setAttribute('viewBox', `0 0 ${bounds.w} ${bounds.h}`);
  svg.setAttribute('preserveAspectRatio', 'none');
  for (const section of state.sections) {
    const rect = svgEl('rect', {
      x: section.x,
      y: section.y,
      width: Math.max(1, section.w),
      height: Math.max(1, section.h),
      fill: section.color,
      opacity: section.key === state.selectedSection ? '0.75' : '0.28',
      stroke: section.color,
      'stroke-width': '0.6',
      'vector-effect': 'non-scaling-stroke',
    });
    svg.append(rect);
  }
  const z = state.cam.z;
  const x = (-state.cam.x) / z;
  const y = (-state.cam.y) / z;
  const w = dom.viewport.clientWidth / z;
  const h = dom.viewport.clientHeight / z;
  svg.append(svgEl('rect', {
    x: Math.max(0, x),
    y: Math.max(0, y),
    width: Math.max(1, Math.min(bounds.w, w)),
    height: Math.max(1, Math.min(bounds.h, h)),
    fill: 'none',
    stroke: '#79b8ff',
    'stroke-width': '2',
    'vector-effect': 'non-scaling-stroke',
  }));
}

function minimapJump(event) {
  const rect = dom.minimapSvg.getBoundingClientRect();
  const x = clamp((event.clientX - rect.left) / rect.width, 0, 1);
  const y = clamp((event.clientY - rect.top) / rect.height, 0, 1);
  centerWorld(x * state.bounds.w, y * state.bounds.h, state.cam.z);
}

/* ----------------------------------------------------------------- layers */

function applyLayers() {
  const body = document.body;
  body.classList.toggle('hide-extends', !state.layers.extends);
  body.classList.toggle('hide-preload', !state.layers.preload);
  body.classList.toggle('hide-load', !state.layers.load);
  body.classList.toggle('hide-runtime', !state.layers.runtime);
  body.classList.toggle('hide-type', !state.layers.type);
  body.classList.toggle('hide-static', !state.layers.static);
  body.classList.toggle('hide-game', !state.layers.game);
  body.classList.toggle('hide-basegame', !state.layers.basegame);
  buildNeighbors();
  if (state.selectedPackage) setPackageDirections(state.selectedPackageCards);
  syncIdleEdges();
  highlightEdges(state.selected);
  renderVisible();
  renderLabels();
}

/* ------------------------------------------------------------------ hash */

function parseHash() {
  const params = new URLSearchParams(location.hash.slice(1));
  const number = (key) => (params.has(key) ? Number(params.get(key)) : NaN);
  return {
    class: params.get('class') || '',
    member: params.get('member') || '',
    section: params.get('section') || '',
    scope: params.get('scope') || '',
    focus: params.get('focus') === '1',
    z: number('z'),
    x: number('x'),
    y: number('y'),
  };
}

function scheduleHash() {
  clearTimeout(state.hashTimer);
  state.hashTimer = setTimeout(updateHash, 250);
}

function updateHash() {
  const center = screenCenterWorld();
  const params = new URLSearchParams();
  if (state.selected) params.set('class', state.selected);
  if (state.selectedMember) params.set('member', state.selectedMember);
  if (state.selectedSection) params.set('section', state.selectedSection);
  params.set('scope', state.scope);
  params.set('z', state.cam.z.toFixed(4));
  params.set('x', center.x.toFixed(1));
  params.set('y', center.y.toFixed(1));
  if (state.focus) params.set('focus', '1');
  history.replaceState(null, '', `#${params.toString()}`);
}

/* ---------------------------------------------------------------- events */

function bindUI() {
  window.addEventListener('resize', () => {
    if (!state.initialized) return;
    scheduleRender();
  });

  for (const button of $$('[data-scope]')) {
    button.addEventListener('click', () => {
      const scope = button.dataset.scope;
      if (scope !== state.scope) loadGraph(scope, { preserve: false });
    });
  }

  dom.search.addEventListener('input', () => {
    clearTimeout(state.searchTimer);
    state.searchTimer = setTimeout(runSearch, 110);
  });
  dom.search.addEventListener('focus', () => {
    if (dom.search.value.trim()) runSearch();
  });
  dom.search.addEventListener('keydown', (event) => {
    const rows = $$('.result', dom.searchResults);
    if (event.key === 'ArrowDown') {
      event.preventDefault();
      state.searchSel = Math.min(rows.length - 1, state.searchSel + 1);
      updateSearchSel();
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      state.searchSel = Math.max(0, state.searchSel - 1);
      updateSearchSel();
    } else if (event.key === 'Enter') {
      event.preventDefault();
      chooseSearch(state.searchSel >= 0 ? state.searchSel : 0);
    } else if (event.key === 'Escape') {
      dom.searchResults.hidden = true;
      dom.search.blur();
    }
  });

  $('#fit').addEventListener('click', fitAll);
  dom.fitSection.addEventListener('click', () => {
    if (state.selectedSection) fitSection(state.selectedSection);
  });
  dom.inspectorToggle?.addEventListener('click', () => setInspector(!state.inspectorOpen));
  dom.inspectorClose?.addEventListener('click', () => setInspector(false));
  dom.inspector.addEventListener('transitionend', (event) => {
    if (event.propertyName === 'width' || event.propertyName === 'flex-basis') scheduleRender();
  });
  dom.sidebarOpen?.addEventListener('click', () => setSidebarDrawer(!dom.sidebar.classList.contains('open')));
  dom.sidebarScrim?.addEventListener('click', () => setSidebarDrawer(false));
  PHONE.addEventListener('change', () => setSidebarDrawer(false));
  $('#relations').addEventListener('click', () => togglePanel(dom.relationsPanel));
  $('#rebuild').addEventListener('click', () => loadGraph(state.scope, { refresh: true, preserve: true }));
  $('#help').addEventListener('click', () => togglePanel(dom.helpPanel));
  $('#sidebar-toggle').addEventListener('click', () => {
    if (PHONE.matches) {
      setSidebarDrawer(false);
      return;
    }
    dom.sidebar.classList.toggle('collapsed');
    scheduleRender();
  });

  for (const close of $$('[data-close]')) {
    close.addEventListener('click', () => {
      const id = close.dataset.close;
      const panel = document.getElementById(id);
      if (panel) panel.hidden = true;
    });
  }

  for (const input of $$('[data-layer]')) {
    input.addEventListener('change', () => {
      const layer = input.dataset.layer;
      state.layers[layer] = input.checked;
      if (layer === 'special') {
        buildEdges();
        renderEdges();
        renderVisible();
        highlightEdges(state.selected);
        applyLayers();
      } else if (layer === 'basegame') {
        relayoutMap();
      } else {
        applyLayers();
      }
    });
  }

  dom.viewport.addEventListener('wheel', (event) => {
    event.preventDefault();
    const scale = event.deltaMode === 1 ? 0.05 : 0.0015;
    zoomAt(event.clientX, event.clientY, Math.exp(-event.deltaY * scale));
  }, { passive: false });

  dom.viewport.addEventListener('pointerdown', onPointerDown);
  dom.viewport.addEventListener('pointermove', onPointerMove);
  dom.viewport.addEventListener('pointerup', onPointerUp);
  dom.viewport.addEventListener('pointercancel', onPointerUp);
  dom.viewport.addEventListener('pointerleave', () => {
    if (!dom.viewport.classList.contains('panning')) dom.tooltip.hidden = true;
  });

  dom.viewport.addEventListener('dblclick', (event) => {
    const box = event.target.closest('.class-box');
    if (box) {
      fitClass(box.dataset.id);
    } else {
      zoomAt(event.clientX, event.clientY, 1.6);
    }
  });

  dom.classes.addEventListener('click', (event) => {
    const box = event.target.closest('.class-box');
    if (box) selectFile(box.dataset.id);
  });
  dom.classes.addEventListener('pointermove', (event) => {
    const box = event.target.closest('.class-box');
    if (!box || state.cam.z >= 0.7) {
      dom.tooltip.hidden = true;
      return;
    }
    const card = state.cards.get(box.dataset.id);
    if (!card) return;
    dom.tooltip.replaceChildren();
    const title = elem('div', 'tt-title', displayName(card.file));
    const meta = elem('div', 'tt-meta', `${card.file.path} · ${card.file.member_count} declarations`);
    dom.tooltip.append(title, meta);
    const rect = dom.viewport.getBoundingClientRect();
    dom.tooltip.style.left = `${event.clientX - rect.left + 14}px`;
    dom.tooltip.style.top = `${event.clientY - rect.top + 14}px`;
    dom.tooltip.hidden = false;
  });
  dom.classes.addEventListener('pointerleave', () => { dom.tooltip.hidden = true; });

  dom.minimapSvg.addEventListener('pointerdown', (event) => {
    event.stopPropagation();
    minimapJump(event);
    dom.minimapSvg.setPointerCapture(event.pointerId);
  });
  dom.minimapSvg.addEventListener('pointermove', (event) => {
    if (event.buttons === 1) minimapJump(event);
  });

  document.addEventListener('pointerdown', (event) => {
    if (!dom.searchResults.hidden && !event.target.closest('.search-wrap')) {
      dom.searchResults.hidden = true;
    }
    if (!dom.relationsPanel.hidden && !event.target.closest('#relations-panel') && !event.target.closest('#relations')) {
      dom.relationsPanel.hidden = true;
    }
    if (!dom.helpPanel.hidden && !event.target.closest('#help-panel') && !event.target.closest('#help')) {
      dom.helpPanel.hidden = true;
    }
  });

  document.addEventListener('keydown', (event) => {
    const tag = event.target.tagName;
    if (tag === 'INPUT' || tag === 'TEXTAREA') return;
    const selectedText = window.getSelection()?.toString() || '';
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'c'
        && state.selected && !selectedText) {
      event.preventDefault();
      copySelected(event.shiftKey ? 'connections' : 'path');
      return;
    }
    const step = 90;
    if (event.key === '/' ) {
      event.preventDefault();
      dom.search.focus();
    } else if (event.key === '0' || event.key.toLowerCase() === 'f') {
      event.preventDefault();
      fitAll();
    } else if (event.key === '+') {
      event.preventDefault();
      zoomAt(dom.viewport.getBoundingClientRect().left + dom.viewport.clientWidth / 2,
        dom.viewport.getBoundingClientRect().top + dom.viewport.clientHeight / 2, 1.25);
    } else if (event.key === '-') {
      event.preventDefault();
      zoomAt(dom.viewport.getBoundingClientRect().left + dom.viewport.clientWidth / 2,
        dom.viewport.getBoundingClientRect().top + dom.viewport.clientHeight / 2, 0.8);
    } else if (event.key === 'ArrowLeft') {
      event.preventDefault(); state.cam.x += step; scheduleRender();
    } else if (event.key === 'ArrowRight') {
      event.preventDefault(); state.cam.x -= step; scheduleRender();
    } else if (event.key === 'ArrowUp') {
      event.preventDefault(); state.cam.y += step; scheduleRender();
    } else if (event.key === 'ArrowDown') {
      event.preventDefault(); state.cam.y -= step; scheduleRender();
    } else if (event.key.toLowerCase() === 'r') {
      event.preventDefault();
      loadGraph(state.scope, { refresh: true, preserve: true });
    } else if (event.key === 'Escape') {
      dom.relationsPanel.hidden = true;
      dom.helpPanel.hidden = true;
      dom.docModal.hidden = true;
      dom.searchResults.hidden = true;
      clearSelection();
    } else if (event.key === '?') {
      event.preventDefault();
      togglePanel(dom.helpPanel);
    }
  });

  dom.viewport.addEventListener('pointermove', (event) => {
    const rect = dom.viewport.getBoundingClientRect();
    const x = (event.clientX - rect.left - state.cam.x) / state.cam.z;
    const y = (event.clientY - rect.top - state.cam.y) / state.cam.z;
    dom.cursorLabel.textContent = `${Math.round(x)}, ${Math.round(y)}`;
  });
}

function togglePanel(panel) {
  const wasHidden = panel.hidden;
  dom.relationsPanel.hidden = true;
  dom.helpPanel.hidden = true;
  panel.hidden = !wasHidden;
}

let pointers = new Map();
let pan = null;
let pinch = null;
let clickCandidate = null;
let dragDistance = 0;

function onPointerDown(event) {
  if (event.button !== 0) return;
  if (event.target.closest('input, button, a, .m-row, .section-label, .popover, .panel, #minimap')) return;
  clickCandidate = event.target.closest('.class-box');
  dragDistance = 0;
  pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
  if (pointers.size === 1) {
    pan = { x: event.clientX, y: event.clientY, camX: state.cam.x, camY: state.cam.y };
    dom.viewport.classList.add('panning');
    dom.viewport.setPointerCapture(event.pointerId);
  } else if (pointers.size === 2) {
    const [a, b] = [...pointers.values()];
    pinch = {
      distance: Math.hypot(a.x - b.x, a.y - b.y),
      center: { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 },
    };
    pan = null;
  }
}

function onPointerMove(event) {
  if (!pointers.has(event.pointerId)) return;
  const last = pointers.get(event.pointerId);
  pointers.set(event.pointerId, { x: event.clientX, y: event.clientY });
  if (pointers.size === 2 && pinch) {
    const [a, b] = [...pointers.values()];
    const distance = Math.hypot(a.x - b.x, a.y - b.y);
    const center = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
    if (distance > 0 && pinch.distance > 0) {
      zoomAt(center.x, center.y, distance / pinch.distance);
      state.cam.x += center.x - pinch.center.x;
      state.cam.y += center.y - pinch.center.y;
      scheduleRender();
    }
    pinch = { distance, center };
    return;
  }
  if (!pan) return;
  const dx = event.clientX - pan.x;
  const dy = event.clientY - pan.y;
  dragDistance = Math.max(dragDistance, Math.hypot(dx, dy));
  state.cam.x = pan.camX + dx;
  state.cam.y = pan.camY + dy;
  scheduleRender();
}

function onPointerUp(event) {
  if (!pointers.has(event.pointerId)) return;
  pointers.delete(event.pointerId);
  if (pointers.size < 2) pinch = null;
  if (pointers.size === 1) {
    const [remaining] = [...pointers.values()];
    pan = { x: remaining.x, y: remaining.y, camX: state.cam.x, camY: state.cam.y };
    return;
  }
  dom.viewport.classList.remove('panning');
  pan = null;
  if (dragDistance < 4) {
    if (clickCandidate) {
      selectFile(clickCandidate.dataset.id);
    } else if (event.target === dom.viewport || event.target === dom.grid
      || event.target === dom.world || event.target === dom.sections) {
      clearSelection();
    }
  }
  clickCandidate = null;
}

window.__diagram = { state, fitAll, fitSection, fitClass, applyCamera, selectFile, revealSelection, repoPath, connectionText, copySelected };
boot();
