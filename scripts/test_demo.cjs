'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const vm = require('node:vm');
const test = require('node:test');
const assert = require('node:assert/strict');
const Demo = require('../website/demo-core.js');
const Assistant = require('../website/bar-assistant.js');

test('catalog has the native specs and all required ingredients exist in inventory', () => {
  assert.ok(Demo.recipes.length >= 31);
  const ids = new Set(Demo.inventory.map(item => item.id));
  for (const recipe of Demo.recipes) {
    for (const line of recipe.ingredients.filter(line => !line.optional)) assert.ok(ids.has(line.id));
  }
  assert.equal(Demo.recipes.find(recipe => recipe.id === 'martini').ingredients[0].amount, 2.5);
  assert.equal(Demo.recipes.find(recipe => recipe.id === 'daiquiri').ingredients[2].amount, 0.75);
});


test('expanded catalog stays searchable and zero-proof drinks work with inventory', () => {
  assert.equal(Demo.recipes.length, 708);
  const names = new Set(Demo.recipes.map(recipe => recipe.id));
  assert.equal(names.size, 708);
  const state = Demo.defaults();
  const zeroProof = Demo.searchRecipes('zero proof', 'all', state);
  assert.equal(zeroProof.length, 16);
  const cooler = Demo.recipes.find(recipe => recipe.id === 'cucumber-lime-cooler');
  assert.ok(cooler);
  const required = cooler.ingredients.filter(line => !line.optional).map(line => line.id);
  assert.equal(Demo.matchRecipe(cooler, required).canMake, true);
  assert.equal(Demo.matchRecipe(cooler, required.slice(1)).canMake, false);
  assert.ok(Demo.searchRecipes('coffee', 'all', state).some(recipe => recipe.id === 'maple-iced-latte'));
});

test('licensed factual catalog remains searchable, scaled and conservatively described', () => {
  const imported = Demo.recipes.filter(recipe => recipe.tags.includes('catalog'));
  assert.equal(imported.length, 645);
  const approvals = require('../docs/RECIPE_PHOTOGRAPHY_APPROVALS.json').approved;
  assert.ok(imported.every(recipe => recipe.garnish === null &&
    recipe.image === (approvals[recipe.id]?.web.path.replace('website/', '') || null)));
  for (const recipe of imported) {
    assert.match(recipe.instructions, /Detailed mixing sequence, garnish, and variations are not included/);
    assert.ok(!recipe.tags.includes('zero proof'));
    for (const line of recipe.ingredients) {
      assert.ok(Demo.units.includes(line.unit));
      assert.ok(line.amount > 0 || ['topUp', 'rinse'].includes(line.unit));
      assert.notEqual(Demo.formatMeasure(line.amount, line.unit, 2, 'ml'), '—');
    }
    const required = recipe.ingredients.filter(line => !line.optional).map(line => line.id);
    assert.equal(Demo.matchRecipe(recipe, required).canMake, true);
  }
  assert.equal(Demo.formatMeasure(1, 'drop', 2, 'ml'), '2 drops');
  assert.equal(Demo.formatMeasure(1, 'tsp', 2, 'oz'), '2 tsp');
  assert.equal(Demo.formatMeasure(1, 'wheel', 2, 'ml'), '2 wheels');
  assert.equal(Demo.formatMeasure(0, 'topUp', 2, 'ml'), 'to top');
});

test('new bars start empty and the starter bar can make a Negroni without garnish', () => {
  const first = Demo.defaults();
  const second = Demo.defaults();
  assert.deepEqual(second.inventory, []);
  first.inventory.push('gin');
  assert.deepEqual(second.inventory, []);
  const match = Demo.matchRecipe('negroni', Demo.starterInventory);
  assert.equal(match.canMake, true);
  assert.deepEqual(match.missing, []);
  assert.deepEqual(match.optionalMissing.map(item => item.id), ['orange']);
});

test('shopping text groups pending items and retains multiple source recipes without duplicate entries', () => {
  let state = Demo.addIngredient(Demo.defaults(), 'Ice', 'shopping');
  const gin = { id: 'gin', name: 'Gin', optional: false };
  state = Demo.addMissing(state, { name: 'Negroni', ingredients: [gin] });
  state = Demo.addMissing(state, { name: 'Martini', ingredients: [gin] });
  state = Demo.addMissing(state, { name: 'Negroni', ingredients: [gin] });
  state = Demo.validateState(JSON.parse(JSON.stringify(state)));
  assert.equal(Demo.shoppingText(state), 'PourSTL Shopping List\n\nFor recipes\n• Gin — for Martini, Negroni\n\nOther items\n• Ice');
  assert.deepEqual(Demo.removeShoppingItem(state, 'gin').shoppingRecipes, {});
  assert.deepEqual(Demo.purchase(state, 'gin').shoppingRecipes, {});
});

test('the browser suggests stocked swaps only for measurable ingredient lines', () => {
  const lime = { id: 'lime-juice', unit: 'oz', optional: false };
  const syrup = { id: 'simple-syrup', unit: 'oz', optional: false };
  const recipe = { ingredients: [lime, syrup] };
  const inventory = ['lemon-juice', 'demerara-syrup'];
  const match = Demo.matchRecipe(recipe, inventory);
  assert.equal(match.canMake, false);
  assert.equal(Demo.canMakeWithSwaps(match, inventory), true);
  assert.equal(Demo.stockedSwap(lime, inventory), 'Lemon juice');
  assert.equal(Demo.stockedSwap({ ...lime, unit: 'wedge' }, inventory), null);
  assert.equal(Demo.canMakeWithSwaps(match, ['lemon-juice']), false);
});

test('taking a bottle out of stock immediately changes matching and can-make filter', () => {
  const state = Demo.defaults();
  state.inventory = Demo.starterInventory.slice();
  assert.deepEqual(Demo.searchRecipes('', 'can-make', state).map(item => item.id), ['negroni']);
  state.inventory = state.inventory.filter(id => id !== 'campari');
  assert.equal(Demo.matchRecipe('negroni', state.inventory).canMake, false);
  assert.deepEqual(Demo.matchRecipe('negroni', state.inventory).missing.map(item => item.id), ['campari']);
  assert.equal(Demo.searchRecipes('', 'can-make', state).length, 0);
});

test('search matches recipe names, normalized ingredient terms and tags', () => {
  const state = Demo.defaults();
  state.inventory = Demo.inventory.map(item => item.id);
  assert.ok(Demo.searchRecipes('  DÁIQUIRI ', 'all', state).some(item => item.id === 'daiquiri'));
  assert.ok(Demo.searchRecipes('dry vermouth', 'all', state).some(item => item.id === 'martini'));
  assert.ok(Demo.searchRecipes('bourbon sour', 'all', state).some(item => item.id === 'whiskey-sour'));
  assert.ok(Demo.searchRecipes('rum', 'can-make', state).length > 3);
  assert.equal(Demo.searchRecipes('nonexistent', 'all', state).length, 0);
});

test('filter empty states offer specific guidance only without a search query', () => {
  assert.equal(Demo.recipeEmptyState('', 'favorites'), 'favorites');
  assert.equal(Demo.recipeEmptyState('  ', 'can-make'), 'can-make');
  assert.equal(Demo.recipeEmptyState('', 'all'), 'search');
  for (const filter of ['all', 'favorites', 'can-make']) {
    assert.equal(Demo.recipeEmptyState('nonexistent', filter), 'search');
  }
});

test('malformed persisted values reset safely without leaking arbitrary fields', () => {
  for (const bad of [null, undefined, false, 'bad json', [], { version: 3 }]) assert.deepEqual(Demo.validateState(bad), Demo.defaults());
  const state = Demo.validateState({version: 1, inventory: ['gin', 'gin', '__proto__', {}, null, 'unknown'], shopping: ['dry-vermouth', 'dry-vermouth', 'constructor'], servings: Infinity, selected: '__proto__', unit: 'html', unsafe: '<script>'});
  assert.deepEqual(state, {...Demo.defaults(), inventory: ['gin'], shopping: ['dry-vermouth']});
  assert.deepEqual(Demo.validateState({version: 1, inventory: [], shopping: []}).inventory, []);
  assert.deepEqual(Demo.validateState({version: 1, inventory: ['gin'], shopping: ['gin', 'campari']}).shopping, ['campari']);
});

test('servings are integer-bounded and only known recipe/unit selections survive', () => {
  assert.equal(Demo.validateState({version: 1, servings: 99}).servings, 24);
  assert.equal(Demo.validateState({version: 1, servings: -5}).servings, 1);
  assert.equal(Demo.validateState({version: 1, servings: 2.9}).servings, 2);
  assert.equal(Demo.validateState({version: 1, servings: '9'}).servings, 1);
  assert.equal(Demo.validateState({version: 1, selected: 'martini', unit: 'ml'}).selected, 'martini');
  assert.equal(Demo.validateState({version: 1, selected: 'martini', unit: 'ml'}).unit, 'ml');
});

test('shopping deduplicates missing ingredients and purchasing changes recipe availability', () => {
  const state = Demo.defaults();
  state.inventory = ['gin'];
  const once = Demo.addMissing(state, 'martini');
  const twice = Demo.addMissing(once, 'martini');
  assert.deepEqual(twice.shopping, ['dry-vermouth']);
  assert.deepEqual(state.shopping, []);
  assert.equal(Demo.matchRecipe('martini', twice.inventory).canMake, false);
  const purchased = Demo.purchase(twice, 'dry-vermouth');
  assert.equal(Demo.matchRecipe('martini', purchased.inventory).canMake, true);
  assert.deepEqual(purchased.shopping, []);
  assert.deepEqual(Demo.purchase(purchased, '__proto__'), purchased);
  assert.deepEqual(Demo.purchase(purchased, 'bourbon'), purchased);
});

test('shopping shared ingredient is listed once across recipes', () => {
  let state = {...Demo.defaults(), inventory: []};
  state = Demo.addMissing(state, 'martini');
  state = Demo.addMissing(state, 'negroni');
  assert.equal(state.shopping.filter(id => id === 'gin').length, 1);
  assert.equal(state.shopping.length, 4);
});

test('Rye in My Bar satisfies rye whiskey without matching unrelated ingredients', () => {
  const bar = {
    ...Demo.defaults(),
    inventory: ['sweet-vermouth', 'angostura-bitters', 'absinthe', 'sugar-cubes', 'peychauds-bitters'],
  };
  const stocked = Demo.addIngredient(bar, 'Rye', 'inventory');
  const flour = Demo.addIngredient(bar, 'Rye Flour', 'inventory');
  for (const recipe of ['manhattan', 'sazerac']) {
    assert.equal(Demo.matchRecipe(recipe, stocked.inventory).canMake, true, recipe);
    assert.deepEqual(Demo.addMissing(stocked, recipe).shopping, [], recipe);
    assert.deepEqual(Demo.addMissing(flour, recipe).shopping, ['rye-whiskey'], recipe);
  }
  assert.deepEqual(Demo.addMissing(stocked, 'old-fashioned').shopping, ['bourbon']);
});

test('saved Rye in My Bar survives reloading as rye whiskey', () => {
  const saved = {
    ...Demo.defaults(),
    ingredientNames: ['Rye'],
    inventory: ['rye', 'sweet-vermouth', 'angostura-bitters'],
  };
  const reloaded = Demo.validateState(saved);
  assert.deepEqual(reloaded.inventory, ['rye-whiskey', 'sweet-vermouth', 'angostura-bitters']);
  assert.deepEqual(Demo.addMissing(reloaded, 'manhattan').shopping, []);
});

test('an ordinary home bar can make the classics whatever name a recipe gives the bottle', () => {
  let bar = Demo.defaults();
  for (const name of ['Gin', 'Bourbon', 'White Rum', 'Tequila', 'Triple Sec', 'Sweet Vermouth', 'Dry Vermouth', 'Lime Juice',
    'Lemon Juice', 'Simple Syrup', 'Soda Water', 'Tonic Water', 'Angostura Bitters', 'Grenadine', 'Orgeat', 'Sugar']) {
    bar = Demo.addIngredient(bar, name, 'inventory');
  }
  for (const id of ['margarita', 'old-fashioned', 'gin-tonic', 'john-collins', 'bacardi-cocktail', 'gin-fizz', 'tom-collins']) {
    const recipe = Demo.resolveRecipe(id);
    assert.ok(recipe, id);
    assert.deepEqual(Demo.matchRecipe(recipe, bar.inventory).missing.map(line => line.name), [], id);
  }
});

test('My Bar lists a bottle once, under a plain name, and finds it by its other names', () => {
  const listed = Demo.listIngredients(Demo.defaults());
  const named = id => listed.find(item => item.id === id)?.name;
  for (const [id, name] of [['orange-liqueur', 'Orange Liqueur'], ['angostura-bitters', 'Angostura Bitters'], ['bourbon', 'Bourbon'],
    ['lime-juice', 'Lime Juice'], ['elderflower-liqueur', 'Elderflower Liqueur'], ['aged-rum', 'Aged Rum'],
    ['creme-de-cacao', 'Crème de Cacao'], ['pimms', 'Pimm’s']]) assert.equal(named(id), name);
  for (const duplicate of ['bourbon-whiskey', 'club-soda', 'tonic', 'triple-sec', 'cointreau', 'angostura-aromatic-bitters', 'grenadine-syrup',
    'orgeat-syrup', 'maraschino', 'light-rum', 'tequila-blanco', 'scotch-whiskey']) assert.equal(named(duplicate), undefined, duplicate);
  const find = query => listed.filter(item => Demo.matchesIngredient(item, query)).map(item => item.id);
  assert.deepEqual(find('Cointreau'), ['orange-liqueur']);
  assert.deepEqual(find('st. germain'), ['elderflower-liqueur']);
  assert.ok(find('campari').includes('campari'));
  assert.equal(find('  ').length, listed.length);
  assert.deepEqual(find('nothing like this'), []);
  assert.equal(Demo.otherIngredientName(listed.find(item => item.id === 'orange-liqueur'), 'cointreau'), 'Cointreau');
  assert.equal(Demo.otherIngredientName(listed.find(item => item.id === 'orange-liqueur'), 'orange'), null);
});

test('brands and spellings people type count as the bottle recipes ask for', () => {
  let bar = Demo.defaults();
  for (const name of ["Hendrick's", 'Kahlúa', 'fresh lime juice', "Maker's Mark", 'club soda']) bar = Demo.addIngredient(bar, name, 'inventory');
  assert.deepEqual(bar.inventory, ['gin', 'coffee-liqueur', 'lime-juice', 'bourbon', 'soda-water']);
  assert.deepEqual(bar.ingredientNames, []);
  assert.deepEqual(Demo.addIngredient(Demo.defaults(), 'Tabasco', 'inventory').inventory, ['hot-sauce']);
});

test('every curated stand-in uses the name My Bar uses', () => {
  for (const id of Object.entries(Assistant.STAND_INS).flat(2)) assert.equal(Demo.ingredientID(id), id);
  const reply = Assistant.answer('What can I substitute for Cointreau?', { ...Demo.defaults(), inventory: ['orange-liqueur'] });
  assert.match(reply.text, /Cointreau already counts as Orange Liqueur in your bar\./);
  assert.match(reply.text, /Cointreau is in your bar\./);
});

test('ice and water never count as missing', () => {
  for (const name of ['Ice', 'Crushed Ice', 'Water', 'Hot water']) {
    const recipe = { ingredients: [{ id: Demo.ingredientID(name), name, optional: false }] };
    assert.equal(Demo.matchRecipe(recipe, []).canMake, true, name);
  }
});

test('bars and lists saved under the old names keep their bottles and the recipes they are for', () => {
  const saved = Demo.validateState({
    ...Demo.defaults(), inventory: ['club-soda', 'cointreau', 'triple-sec', 'fresh-lime-juice'], ingredientNames: ['Fresh lime juice'],
    shopping: ['bourbon-whiskey', 'grenadine-syrup'],
    shoppingRecipes: { 'bourbon-whiskey': ['Gold Rush'], bourbon: ['Old Fashioned'], 'grenadine-syrup': ['Jack Rose'] },
  });
  assert.deepEqual(saved.inventory, ['soda-water', 'orange-liqueur', 'lime-juice']);
  assert.deepEqual(saved.shopping, ['bourbon', 'grenadine']);
  assert.deepEqual(saved.shoppingRecipes, { bourbon: ['Gold Rush', 'Old Fashioned'], grenadine: ['Jack Rose'] });
  for (const bad of [null, 'text', ['list'], { bourbon: 'text' }, { __proto__: ['x'] }]) {
    assert.deepEqual(Demo.validateState({ ...Demo.defaults(), shopping: ['bourbon'], shoppingRecipes: bad }).shoppingRecipes, {});
  }
});

test('measures are rounded the way the iPhone app rounds them', () => {
  for (const [amount, unit, preference, shown] of [
    [50, 'ml', 'oz', '1.75 oz'], [15, 'ml', 'oz', '0.5 oz'], [60, 'ml', 'oz', '2 oz'], [0.74, 'oz', 'oz', '0.75 oz'],
    [2.5, 'ml', 'oz', '0.08 oz'], [7.4, 'ml', 'ml', '7.5 ml'], [45, 'ml', 'ml', '45 ml'], [2, 'oz', 'ml', '59 ml'],
  ]) assert.equal(Demo.formatMeasure(amount, unit, 1, preference), shown);
  for (const line of Demo.recipes.flatMap(recipe => recipe.ingredients).filter(item => ['oz', 'ml'].includes(item.unit))) {
    assert.match(Demo.formatMeasure(line.amount, line.unit, 1, 'oz'), /^(?:\d+(?:\.25|\.5|\.75)?|0\.\d\d?) oz$/);
    assert.match(Demo.formatMeasure(line.amount, line.unit, 1, 'ml'), /^(?:\d+|\d\.5) ml$/);
  }
  const scaled = Assistant.answer('Scale the Negroni for 3', { ...Demo.defaults(), unit: 'ml' });
  assert.match(scaled.text, /89 ml Gin/);
});

test('scaling and conversion retain small/countable native units', () => {
  assert.equal(Demo.formatMeasure(2, 'oz', 1, 'ml'), '59 ml');
  assert.equal(Demo.formatMeasure(0.75, 'oz', 3, 'ml'), '67 ml');
  assert.equal(Demo.formatMeasure(2.5, 'oz', 2, 'oz'), '5 oz');
  assert.equal(Demo.formatMeasure(29.5735, 'ml', 1, 'oz'), '1 oz');
  assert.equal(Demo.formatMeasure(3, 'dash', 2, 'ml'), '6 dashes');
  assert.equal(Demo.formatMeasure(1, 'cube', 1, 'ml'), '1 cube');
  assert.equal(Demo.formatMeasure(1, 'cube', 2, 'ml'), '2 cubes');
  assert.equal(Demo.formatMeasure(1, 'each', 2, 'oz'), '2');
  assert.equal(Demo.formatMeasure(NaN, 'oz', 2, 'ml'), '—');
  assert.equal(Demo.formatMeasure(1, 'oz', 500, 'oz'), '24 oz');
});

test('copied recipe text includes selected quantities, optional items, and full instructions', () => {
  const text = Demo.recipeText('old-fashioned', 2, 'ml');
  assert.match(text, /Old Fashioned — 2 servings/);
  assert.match(text, /118 ml Bourbon/);
  assert.match(text, /6 dashes Angostura Bitters/);
  assert.match(text, /2 twists Orange Twist \(optional\)/);
  assert.match(text, /Muddle until dissolved/);
  assert.match(text, /Check ingredients and allergies/);
  assert.equal(Demo.recipeText('not-a-recipe', 1, 'oz'), '');
});

test('custom recipes, flavors, and favorites survive validation and can use the shopping flow', () => {
  const id = 'custom-7d8cc6b0-4650-4b35-a9b7-a465a1e3352d';
  const recipe = {
    id, name: 'Yuzu Fizz', instructions: 'Stir over ice.',
    ingredients: [
      { name: 'Yuzu syrup', amount: 20, unit: 'ml', note: 'Use chilled' },
      { name: 'Soda water', unit: 'topUp', optional: true },
    ],
  };
  let state = Demo.validateState({
    ...Demo.defaults(), customRecipes: [recipe], favorites: [id], selected: id,
  });
  assert.equal(state.selected, id);
  assert.equal(Demo.searchRecipes('yuzu', 'favorites', state)[0].id, id);
  assert.ok(Demo.recipeText(state.customRecipes[0], 2, 'ml').includes('40 ml Yuzu syrup — Use chilled'));
  state = Demo.addMissing(state, id);
  assert.deepEqual(state.shopping, ['yuzu-syrup']);
  state = Demo.purchase(state, 'yuzu-syrup');
  assert.equal(Demo.matchRecipe(state.customRecipes[0], state.inventory).canMake, true);
  const reloaded = Demo.validateState(JSON.parse(JSON.stringify(state)));
  assert.deepEqual(reloaded, state);
  const deleted = Demo.validateState({ ...reloaded, customRecipes: [] });
  assert.deepEqual(deleted.favorites, []);
  assert.deepEqual(deleted.inventory, ['yuzu-syrup']);
});

test('manual shopping supports restocking and preserves previous browser data', () => {
  let state = Demo.validateState({ version: 1, inventory: ['gin'], shopping: ['dry-vermouth'], selected: 'martini' });
  state = Demo.addIngredient(state, 'Gin', 'shopping');
  state = Demo.addIngredient(state, 'Agave nectar', 'inventory');
  assert.deepEqual(state.inventory, ['gin', 'agave-syrup']);
  assert.deepEqual(state.shopping, ['dry-vermouth', 'gin']);
  assert.equal(state.selected, 'martini');
  assert.deepEqual(Demo.purchase(state, 'gin').inventory, state.inventory);
  assert.equal(Demo.addIngredient(state, '  ', 'inventory'), state);
});

function bootTryPage({ compact = false, singleColumn = false, clipboardWrite, execCommandResult = false, initialState, beacon, fetchMock, secureContext = Boolean(clipboardWrite), visibilityState = 'visible', search = '' } = {}) {
  const siteDir = path.join(__dirname, '..', 'website');
  const html = fs.readFileSync(path.join(siteDir, 'try.html'), 'utf8');
  const ids = new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(match => match[1]));

  const documentListeners = new Map();
  const doc = {
    activeElement: null,
    visibilityState,
    execCommand: () => execCommandResult,
    addEventListener: (type, listener) => documentListeners.set(type, listener),
    removeEventListener: (type, listener) => {
      if (documentListeners.get(type) === listener) documentListeners.delete(type);
    },
  };
  class FakeElement {
    constructor(tag, id = '', className = '') {
      this.tagName = tag.toUpperCase();
      this.id = id;
      this.className = className;
      this.hidden = false;
      this.disabled = false;
      this.checked = false;
      this.value = '';
      this.textContent = '';
      this.scrollTop = 0;
      this.scrollHeight = 0;
      this.children = [];
      this.parentNode = null;
      this.dataset = {};
      this.style = {};
      this.attributes = new Map();
      this.listeners = new Map();
      this.focusCount = 0;
      this.classList = {
        toggle: (name, force) => {
          const classes = new Set(this.className.split(/\s+/).filter(Boolean));
          const add = force === undefined ? !classes.has(name) : Boolean(force);
          if (add) classes.add(name);
          else classes.delete(name);
          this.className = [...classes].join(' ');
        },
      };
    }
    get firstElementChild() { return this.children[0] || null; }
    get lastElementChild() { return this.children[this.children.length - 1] || null; }
    get disabled() { return this._disabled; }
    set disabled(disabled) {
      this._disabled = Boolean(disabled);
      if (this._disabled && doc.activeElement === this) doc.activeElement = doc.body;
    }
    setAttribute(name, value) { this.attributes.set(name, String(value)); }
    getAttribute(name) { return this.attributes.get(name) ?? null; }
    toggleAttribute(name, force) {
      if (force) this.attributes.set(name, '');
      else this.attributes.delete(name);
    }
    addEventListener(type, listener) {
      if (!this.listeners.has(type)) this.listeners.set(type, []);
      this.listeners.get(type).push(listener);
    }
    remove() {
      if (!this.parentNode) return;
      this.parentNode.children = this.parentNode.children.filter(child => child !== this);
      this.parentNode = null;
      if (doc.activeElement === this) doc.activeElement = doc.body;
    }
    append(...nodes) {
      for (const node of nodes) {
        if (typeof node === 'string') continue;
        node.remove();
        node.parentNode = this;
        this.children.push(node);
      }
    }
    prepend(...nodes) {
      for (let i = nodes.length - 1; i >= 0; i--) {
        const node = nodes[i];
        if (typeof node === 'string') continue;
        node.remove();
        node.parentNode = this;
        this.children.unshift(node);
      }
    }
    replaceChildren(...nodes) {
      for (const child of this.children) child.parentNode = null;
      this.children = [];
      this.append(...nodes);
    }
    contains(target) {
      let current = target;
      while (current) {
        if (current === this) return true;
        current = current.parentNode;
      }
      return false;
    }
    focus() {
      doc.activeElement = this;
      this.focusCount += 1;
    }
    select() { this.selected = true; this.focus(); }
    scrollIntoView() {}
    getBoundingClientRect() { return { top: 0 }; }
    querySelector(selector) {
      const classMatch = /^\.([a-z0-9-]+)$/i.exec(selector);
      const recipeMatch = /^\[data-recipe="([^"]+)"\]$/.exec(selector);
      for (const child of this.children) {
        if (classMatch && child.className?.split(/\s+/).includes(classMatch[1])) return child;
        if (recipeMatch && child.dataset?.recipe === recipeMatch[1]) return child;
        const found = child.querySelector?.(selector);
        if (found) return found;
      }
      return null;
    }
  }

  const byId = new Map();
  for (const id of ids) {
    const el = new FakeElement('div', id);
    if (id === 'workspace' || id === 'manual-copy' || id === 'assistant-online-option' || id === 'assistant-challenge-notice' || id === 'assistant-challenge-widget' || id === 'assistant-agent-option' || id === 'assistant-stop') el.hidden = true;
    byId.set(id, el);
  }
  const barPanel = new FakeElement('section', '', 'panel bar-panel');
  const recipesPanel = new FakeElement('section', '', 'panel recipes-panel');
  const detailPanel = new FakeElement('section', '', 'panel detail-panel');
  byId.get('inventory-controls').append(byId.get('stock-name'));
  barPanel.append(byId.get('bar-title'), byId.get('inventory-toggle'), byId.get('inventory-controls'));
  recipesPanel.append(byId.get('recipes'));
  byId.get('workspace').append(barPanel, recipesPanel, detailPanel);

  const root = new FakeElement('body');
  root.append(byId.get('workspace'));

  doc.body = root;
  doc.head = new FakeElement('head');
  doc.getElementById = id => byId.get(id) || null;
  doc.querySelector = selector => root.querySelector(selector);
  doc.createElement = tag => new FakeElement(tag);
  doc.createElementNS = (_ns, tag) => new FakeElement(tag);
  doc.createTextNode = text => ({ textContent: String(text), remove() {}, parentNode: null });

  const mediaQueries = new Map();
  const makeMediaQuery = (query, initial) => {
    const listeners = [];
    const mql = {
      media: query,
      matches: initial,
      addEventListener(type, fn) { if (type === 'change') listeners.push(fn); },
      setMatches(next) {
        this.matches = next;
        for (const fn of listeners) fn({ matches: next, media: query });
      },
    };
    mediaQueries.set(query, mql);
    return mql;
  };

  const storage = new Map();
  if (initialState) storage.set('pour.browser-demo.v1', JSON.stringify(initialState));
  const windowListeners = new Map();
  const timeouts = new Map();
  let nextTimeout = 0;
  const navigator = clipboardWrite ? { clipboard: { writeText: clipboardWrite } } : {};
  if (beacon) navigator.sendBeacon = beacon;
  const win = {
    document: doc,
    navigator,
    Blob: globalThis.Blob,
    isSecureContext: secureContext,
    AbortController: globalThis.AbortController,
    TextDecoder: globalThis.TextDecoder,
    TextEncoder: globalThis.TextEncoder,
    structuredClone: globalThis.structuredClone,
    localStorage: {
      getItem: key => (storage.has(key) ? storage.get(key) : null),
      setItem: (key, value) => storage.set(key, String(value)),
      removeItem: key => storage.delete(key),
    },
    matchMedia(query) {
      if (mediaQueries.has(query)) return mediaQueries.get(query);
      if (query.includes('1000px')) return makeMediaQuery(query, compact);
      if (query.includes('700px')) return makeMediaQuery(query, singleColumn);
      return makeMediaQuery(query, false);
    },
    addEventListener: (type, listener) => windowListeners.set(type, listener),
    setTimeout(callback) {
      timeouts.set(++nextTimeout, callback);
      return nextTimeout;
    },
    clearTimeout: id => timeouts.delete(id),
    setInterval: () => 0,
    clearInterval() {},
    confirm: () => true,
    crypto: globalThis.crypto,
    fetch: fetchMock,
    location: { pathname: '/try', search },
    URLSearchParams,
  };
  win.window = win;

  const context = vm.createContext(win);
  for (const file of ['recipe-catalog.js', 'ingredient-names.js', 'demo-core.js', 'bar-assistant.js', 'bar-agent-tools.js', 'bar-agent.js', 'feature-analytics.js', 'try.js']) {
    vm.runInContext(fs.readFileSync(path.join(siteDir, file), 'utf8'), context, { filename: file });
  }
  return { byId, doc, win, barPanel, recipesPanel, detailPanel, mediaQueries, timeouts, windowListeners, documentListeners, storage };
}

test('/try starts cleanly and orders panels for desktop and single-column viewports', () => {
  const desktop = bootTryPage({ compact: false, singleColumn: false });
  assert.equal(desktop.byId.get('workspace').hidden, false);
  assert.equal(desktop.byId.get('workspace').firstElementChild, desktop.barPanel);
  assert.ok(desktop.byId.get('recipes').children.length >= 31);

  const phone = bootTryPage({ compact: true, singleColumn: true });
  assert.equal(phone.byId.get('workspace').hidden, false);
  assert.equal(phone.byId.get('workspace').lastElementChild, phone.barPanel);

  // Breakpoint toggle moves My Bar between end and start while preserving focus inside it.
  const stockInput = desktop.byId.get('stock-name');
  stockInput.focus();
  const focusBefore = stockInput.focusCount;
  const singleColumn = desktop.mediaQueries.get('(max-width: 700px)');
  singleColumn.setMatches(true);
  assert.equal(desktop.byId.get('workspace').lastElementChild, desktop.barPanel);
  assert.equal(desktop.doc.activeElement, stockInput);
  assert.ok(stockInput.focusCount > focusBefore);

  singleColumn.setMatches(false);
  assert.equal(desktop.byId.get('workspace').firstElementChild, desktop.barPanel);
  assert.equal(desktop.doc.activeElement, stockInput);
});

test('successful recipe copy announces beside its action and restores focus to Copy', async () => {
  let copiedText = '';
  const page = bootTryPage({ clipboardWrite: async text => { copiedText = text; } });
  const copy = page.byId.get('copy');
  copy.focus();
  page.byId.get('feedback').textContent = 'Previous status.';
  page.byId.get('copy-feedback').textContent = 'Old copy status.';

  const pendingCopy = copy.listeners.get('click')[0]();
  assert.equal(page.doc.activeElement, page.doc.body);
  await pendingCopy;

  assert.match(copiedText, /Negroni/);
  assert.equal(page.byId.get('copy-label').textContent, 'Copied');
  assert.equal(page.byId.get('copy-icon').getAttribute('hidden'), '');
  assert.equal(page.byId.get('copied-icon').getAttribute('hidden'), null);
  assert.equal(page.byId.get('copy-feedback').textContent, 'Negroni recipe copied to clipboard.');
  assert.equal(page.byId.get('feedback').textContent, '');
  assert.equal(page.doc.activeElement, copy);
  assert.equal(page.byId.get('manual-copy').hidden, true);

  assert.equal(page.timeouts.size, 1);
  page.timeouts.values().next().value();
  assert.equal(page.byId.get('copy-label').textContent, 'Copy recipe');
  assert.equal(page.byId.get('copy-icon').getAttribute('hidden'), null);
  assert.equal(page.byId.get('copied-icon').getAttribute('hidden'), '');
  assert.equal(page.byId.get('copy-feedback').textContent, '');
  assert.equal(page.doc.activeElement, copy);
});

for (const mode of ['clipboard', 'legacy', 'manual']) {
  test(`shopping copy preserves or restores focus as appropriate for ${mode}`, async () => {
    let resolve, reject;
    const promise = new Promise((res, rej) => { resolve = res; reject = rej; });
    const page = bootTryPage({
      initialState: Demo.addIngredient(Demo.defaults(), 'Gin', 'shopping'),
      clipboardWrite: () => promise,
      execCommandResult: mode === 'legacy',
    });
    const copy = page.byId.get('copy-shopping');
    const input = page.byId.get('shopping-name');
    copy.focus();
    const pending = copy.listeners.get('click')[0]();
    input.focus();
    if (mode === 'clipboard') resolve();
    else reject(new Error('denied'));
    await pending;

    if (mode === 'manual') {
      const text = page.byId.get('shopping-copy-text');
      assert.equal(page.byId.get('shopping-copy-fallback').hidden, false);
      assert.equal(page.doc.activeElement, text);
      assert.equal(text.selected, true);
    } else {
      assert.equal(page.doc.activeElement, input);
      assert.equal(input.focusCount, mode === 'legacy' ? 2 : 1);
      assert.equal(page.byId.get('feedback').textContent, 'Shopping list copied to clipboard.');
    }
  });
}

test('a rejected clipboard write cannot show a shopping list cleared during the write', async () => {
  let rejectClipboard;
  const clipboardWrite = new Promise((_, reject) => { rejectClipboard = reject; });
  const page = bootTryPage({
    initialState: Demo.addIngredient(Demo.defaults(), 'Gin', 'shopping'),
    clipboardWrite: () => clipboardWrite,
  });
  const pendingCopy = page.byId.get('copy-shopping').listeners.get('click')[0]();

  page.byId.get('reset-dialog').close = () => {};
  page.byId.get('confirm-reset').listeners.get('click')[0]();
  rejectClipboard(new Error('denied'));
  await pendingCopy;

  assert.equal(page.byId.get('shopping-copy-fallback').hidden, true);
  assert.equal(page.byId.get('shopping-copy-text').value ?? '', '');
});

test('pending recipe copy preserves focus moved to another control', async () => {
  let completeClipboardWrite;
  const clipboardWrite = new Promise(resolve => { completeClipboardWrite = resolve; });
  const page = bootTryPage({ clipboardWrite: () => clipboardWrite });
  const copy = page.byId.get('copy');
  const search = page.byId.get('search');
  copy.focus();

  const pendingCopy = copy.listeners.get('click')[0]();
  search.focus();
  completeClipboardWrite();
  await pendingCopy;

  assert.equal(page.doc.activeElement, search);
  assert.equal(copy.focusCount, 1);
  assert.equal(page.byId.get('copy-feedback').textContent, 'Negroni recipe copied to clipboard.');
});

test('successful legacy copy fallback restores focus to Copy when it did not move', async () => {
  const page = bootTryPage({ execCommandResult: true });
  const copy = page.byId.get('copy');
  copy.focus();

  await copy.listeners.get('click')[0]();

  assert.equal(page.doc.activeElement, copy);
  assert.equal(page.byId.get('copy-feedback').textContent, 'Negroni recipe copied to clipboard.');
});

test('legacy copy fallback preserves a control focused while clipboard was pending', async () => {
  let denyClipboardWrite;
  const clipboardWrite = new Promise((_resolve, reject) => { denyClipboardWrite = reject; });
  const page = bootTryPage({ clipboardWrite: () => clipboardWrite, execCommandResult: true });
  const copy = page.byId.get('copy');
  const search = page.byId.get('search');
  copy.focus();

  const pendingCopy = copy.listeners.get('click')[0]();
  search.focus();
  denyClipboardWrite(new Error('denied'));
  await pendingCopy;

  assert.equal(page.doc.activeElement, search);
  assert.equal(page.byId.get('copy-feedback').textContent, 'Negroni recipe copied to clipboard.');
});

test('pending copy does not restore stale confirmation after servings change', async () => {
  let completeClipboardWrite;
  const clipboardWrite = new Promise(resolve => { completeClipboardWrite = resolve; });
  const page = bootTryPage({ clipboardWrite: () => clipboardWrite });
  const copy = page.byId.get('copy');
  const more = page.byId.get('more');
  const copyFeedback = page.byId.get('copy-feedback');
  copy.focus();

  const pendingCopy = copy.listeners.get('click')[0]();
  more.focus();
  more.listeners.get('click')[0]();
  completeClipboardWrite();
  await pendingCopy;

  assert.equal(copyFeedback.textContent, '');
  assert.equal(page.byId.get('copy-label').textContent, 'Copy recipe');
  assert.equal(page.doc.activeElement, more);
  assert.equal(copy.focusCount, 1);
});

test('pending copy does not announce success after a same-ID recipe edit syncs from another tab', async () => {
  const recipe = {
    id: 'custom-7d8cc6b0-4650-4b35-a9b7-a465a1e3352d',
    name: 'Yuzu Fizz',
    instructions: 'Stir over ice.',
    ingredients: [{ name: 'Yuzu syrup', amount: 20, unit: 'ml' }],
  };
  const initialState = { ...Demo.defaults(), customRecipes: [recipe], selected: recipe.id };
  let completeClipboardWrite;
  let copiedText;
  const page = bootTryPage({
    initialState,
    clipboardWrite: text => {
      copiedText = text;
      return new Promise(resolve => { completeClipboardWrite = resolve; });
    },
  });
  const pendingCopy = page.byId.get('copy').listeners.get('click')[0]();
  assert.match(copiedText, /Stir over ice\./);

  const editedRecipe = { ...recipe, instructions: 'Shake with ice.' };
  page.windowListeners.get('storage')({
    key: 'pour.browser-demo.v1',
    newValue: JSON.stringify({ ...initialState, customRecipes: [editedRecipe] }),
  });
  assert.equal(page.byId.get('recipe-title').textContent, 'Yuzu Fizz');
  assert.equal(page.byId.get('instructions').textContent, editedRecipe.instructions);

  completeClipboardWrite();
  await pendingCopy;
  assert.equal(page.byId.get('copy-feedback').textContent, '');
  assert.equal(page.byId.get('copy-label').textContent, 'Copy recipe');
});

test('recipe selection, servings, and units clear the previous copy confirmation', async () => {
  const page = bootTryPage({ singleColumn: true, clipboardWrite: async () => {} });
  const copy = page.byId.get('copy').listeners.get('click')[0];
  const status = page.byId.get('copy-feedback');
  const copyLabel = page.byId.get('copy-label');

  await copy();
  page.byId.get('more').listeners.get('click')[0]();
  assert.equal(status.textContent, '');
  assert.equal(copyLabel.textContent, 'Copy recipe');
  assert.equal(page.timeouts.size, 0);

  await copy();
  page.byId.get('unit-ml').listeners.get('click')[0]();
  assert.equal(status.textContent, '');
  assert.equal(copyLabel.textContent, 'Copy recipe');

  await copy();
  const otherRecipe = page.byId.get('recipes').children.find(button => button.dataset.recipe !== 'negroni');
  otherRecipe.listeners.get('click')[0]();
  assert.notEqual(page.byId.get('recipe-title').textContent, 'Negroni');
  assert.equal(status.textContent, '');
  assert.equal(copyLabel.textContent, 'Copy recipe');
});

test('blocked recipe copy keeps the selected manual-copy flow and close focus return', async () => {
  const page = bootTryPage({ clipboardWrite: async () => { throw new Error('denied'); }, execCommandResult: false });
  const copy = page.byId.get('copy');

  await copy.listeners.get('click')[0]();

  assert.equal(page.byId.get('copy-feedback').textContent, '');
  assert.equal(page.byId.get('copy-label').textContent, 'Copy recipe');
  assert.match(page.byId.get('feedback').textContent, /blocked clipboard access/);
  assert.equal(page.byId.get('manual-copy').hidden, false);
  assert.match(page.byId.get('recipe-copy').value, /Negroni/);
  assert.equal(page.byId.get('recipe-copy').selected, true);
  assert.equal(page.doc.activeElement, page.byId.get('recipe-copy'));

  page.byId.get('close-copy').listeners.get('click')[0]();
  assert.equal(page.byId.get('manual-copy').hidden, true);
  assert.equal(page.doc.activeElement, copy);
});

test('reviewed per-recipe photo is mapped uniquely; missing photos are explicitly pending', () => {
  const approved = require('../docs/RECIPE_PHOTOGRAPHY_APPROVALS.json').approved;
  const martini = Demo.recipes.find(r => r.id === 'martini');
  assert.equal(martini.image, 'assets/recipes/martini.webp');
  assert.equal(approved.martini.native_asset, 'RecipePhotography/recipe-martini');
  assert.equal(new Set(Object.values(approved).map(row => row.web.sha256)).size, Object.keys(approved).length);
  const page = bootTryPage();
  const media = page.byId.get('recipe-media');
  const select = id => page.byId.get('recipes').children.find(button => button.dataset.recipe === id).listeners.get('click')[0]();
  select('martini');
  assert.equal(media.children[0].src, martini.image);
  assert.equal(media.children[0].alt, 'Martini photograph');
  const failed = media.children[0];
  failed.listeners.get('error')[0]();
  assert.ok(media.children.some(child => child.textContent === 'Photo unavailable'));
  const pending = Demo.recipes.find(r => !r.image);
  select(pending.id);
  assert.ok(media.children.some(child => child.textContent === 'Photo pending'));
  failed.listeners.get('error')[0]();
  assert.ok(media.children.some(child => child.textContent === 'Photo pending'), 'late errors cannot replace new selection');
});

test('reviewed photo routes cache only same-origin WebP photos on demand', async () => {
  const origin = 'https://pourstl.com';
  const handlers = new Map(), entries = new Map();
  let calls = 0, result = new Response('photo', {headers: {'Content-Type': 'image/webp'}});
  vm.runInNewContext(fs.readFileSync(path.join(__dirname, '..', 'website', 'web-app-worker.js'), 'utf8'), {
    self: { location: { origin }, addEventListener: (type, handler) => handlers.set(type, handler) },
    caches: { open: async () => ({ match: async key => entries.get(key), put: async (key,value) => entries.set(key,value) }) },
    fetch: async () => {calls++; return result;}, URL, Response,
  });
  const dispatch = url => {
    let response;
    handlers.get('fetch')({ request: {url,method:'GET',mode:'cors'}, respondWith: value => { response=value; } });
    return response;
  };
  const photo = '/assets/recipes/martini.webp';
  assert.equal(await (await dispatch(origin+photo)).text(), 'photo');
  assert.equal(entries.size,1);
  assert.equal(await (await dispatch(origin+photo)).text(), 'photo');
  assert.equal(calls,1);
  result = new Response('<html>', {headers:{'Content-Type':'text/html'}});
  await dispatch(origin+'/assets/recipes/no-photo.webp');
  assert.equal(entries.size,1,'HTML fallback must not be cached as a photograph');
  assert.equal(dispatch(origin+photo+'?changed=1'),undefined);
  assert.equal(dispatch('https://elsewhere.example'+photo),undefined);
  assert.equal(dispatch(origin+'/api/bartender'),undefined);
});

test('service worker redirects /try/ to the cached offline app route', async () => {
  const origin = 'https://pourstl.com';
  const handlers = new Map();
  const appPage = new Response('PourSTL Web');
  const worker = fs.readFileSync(path.join(__dirname, '..', 'website', 'web-app-worker.js'), 'utf8');
  vm.runInNewContext(worker, {
    self: { location: { origin }, addEventListener: (type, handler) => handlers.set(type, handler) },
    caches: { open: async () => ({ match: async entry => entry === '/try' ? appPage : undefined }) },
    fetch: () => { throw new Error('Network unavailable'); },
    URL,
    Response,
  });
  function dispatch(request) {
    let response;
    handlers.get('fetch')({ request, respondWith: value => { response = value; } });
    return response;
  }
  const request = { url: origin + '/try/?saved=1', method: 'GET', mode: 'navigate' };
  const redirect = await dispatch(request);
  assert.ok(redirect, 'worker handles the trailing-slash navigation');
  assert.equal(redirect.status, 308);
  const url = redirect.headers.get('Location');
  assert.equal(url, origin + '/try?saved=1');
  assert.equal(await dispatch({ ...request, url }), appPage);
  assert.equal(dispatch({ ...request, mode: 'cors' }), undefined);
  assert.equal(dispatch({ ...request, url: origin + '/support/' }), undefined);
  assert.equal(dispatch({ ...request, url: origin + '/api/bartender', mode: 'cors' }), undefined, 'never cache capability/session responses');
});

test('bar assistant parses intents accurately including scaling, substitutions, dietary, and privacy', () => {
  assert.deepEqual(Assistant.parseIntent('What can I make?'), { type: 'whatCanIMake', focus: null });
  assert.deepEqual(Assistant.parseIntent('What can I make with Beefeater?'), { type: 'whatCanIMake', focus: 'beefeater' });
  assert.deepEqual(Assistant.parseIntent('What can I substitute for Campari?'), { type: 'substitution', ingredient: 'campari', recipeName: null });
  assert.deepEqual(Assistant.parseIntent("I don't have Campari in a Negroni"), { type: 'substitution', ingredient: 'campari', recipeName: 'negroni' });
  assert.deepEqual(Assistant.parseIntent('Scale the Negroni for 4'), { type: 'scale', recipeQuery: 'negroni', servings: 4 });
  assert.deepEqual(Assistant.parseIntent('Half the Daiquiri'), { type: 'scale', recipeQuery: 'daiquiri', servings: 0.5 });
  assert.deepEqual(Assistant.parseIntent('Scale Negroni for -2'), { type: 'scale', recipeQuery: 'negroni', servings: -2 });
  assert.deepEqual(Assistant.parseIntent('How do I make a Negroni for 4?'), { type: 'recipe', recipeQuery: 'negroni', servings: 4 });
  assert.deepEqual(Assistant.parseIntent('What am I missing for a Martini?'), { type: 'missingIngredients', recipeQuery: 'martini' });
  assert.deepEqual(Assistant.parseIntent("What's in my bar?"), { type: 'inventory', mode: 'stocked' });
  assert.deepEqual(Assistant.parseIntent("What's out of stock?"), { type: 'inventory', mode: 'outOfStock' });
  assert.deepEqual(Assistant.parseIntent('Do you upload my bar to the cloud?'), { type: 'privacy' });
  assert.deepEqual(Assistant.parseIntent('Is my bar stored on the cloud?'), { type: 'privacy' });
  assert.deepEqual(Assistant.parseIntent('Do you use cloud storage?'), { type: 'privacy' });
  assert.deepEqual(Assistant.parseIntent('Are my questions saved?'), { type: 'privacy' });
  assert.deepEqual(Assistant.parseIntent('Scale the Cloud Nine for 4'), { type: 'scale', recipeQuery: 'cloud nine', servings: 4 });
  assert.deepEqual(Assistant.parseIntent('What can I make with extra virgin olive oil?'), { type: 'whatCanIMake', focus: 'extra virgin olive oil' });
  assert.deepEqual(Assistant.parseIntent('What can I make tonight?'), { type: 'whatCanIMake', focus: null });
  assert.deepEqual(Assistant.parseIntent('How do I make a Negroni for 1/2?'), { type: 'recipe', recipeQuery: 'negroni', servings: 0.5 });
  assert.deepEqual(Assistant.parseIntent('What is gluten free and vegan?'), { type: 'unsupportedDietaryRequest' });
  assert.deepEqual(Assistant.parseIntent('How do I make a virgin Margarita?'), { type: 'unsupportedDietaryRequest' });
  assert.deepEqual(Assistant.parseIntent('   '), { type: 'empty' });
  assert.deepEqual(Assistant.parseIntent('Tell me a joke'), { type: 'unrecognized' });
});

test('bar assistant answers from My Bar, custom recipes, stand-ins, and scaling preferences', () => {
  const empty = Demo.defaults();
  const emptyReply = Assistant.answer('What can I make?', empty);
  assert.match(emptyReply.text, /My Bar is empty/);
  assert.equal(emptyReply.sourceNote, Assistant.ON_DEVICE_NOTE);

  const emptyWithShopping = Assistant.answer("What's in my bar?", { ...empty, shopping: ['dry-vermouth'] });
  assert.match(emptyWithShopping.text, /My Bar is empty/);
  assert.match(emptyWithShopping.text, /On your shopping list \(1\): Dry Vermouth\./);

  const state = { ...Demo.defaults(), inventory: [...Demo.starterInventory, 'aperol'], unit: 'ml' };
  const makeReply = Assistant.answer('What can I make?', state);
  assert.match(makeReply.text, /You can make 1 drink from My Bar:/);
  assert.match(makeReply.text, /Negroni/);

  const focusReply = Assistant.answer('What can I make with Beefeater?', state);
  assert.match(focusReply.text, /Negroni/);

  const unstockedOptionalFocus = Assistant.answer('What can I make with Orange Twist?', state);
  assert.match(unstockedOptionalFocus.text, /No drinks that use Orange Twist can be made/);
  assert.match(unstockedOptionalFocus.text, /Negroni - missing Orange Twist/);

  const subReply = Assistant.answer('What can I substitute for Campari in a Negroni?', state);
  assert.match(subReply.text, /Negroni uses Campari/);
  assert.match(subReply.text, /Aperol - in your bar/);

  const proseccoSub = Assistant.answer('What can I substitute for Prosecco?', { ...Demo.defaults(), inventory: ['prosecco'] });
  assert.match(proseccoSub.text, /Prosecco is in your bar/);

  const constructorSub = Assistant.answer('What can I substitute for constructor?', state);
  assert.match(constructorSub.text, /don't have a stand-in/);

  const scaleMl = Assistant.answer('Scale the Negroni for 4', state);
  assert.match(scaleMl.text, /Negroni for 4 servings:/);
  assert.match(scaleMl.text, /ml/);

  const halfOz = Assistant.answer('Half the Negroni', { ...state, unit: 'oz' });
  assert.match(halfOz.text, /half the written spec/);
  assert.match(halfOz.text, /0\.5 oz/);

  const fractionRecipe = Assistant.answer('How do I make a Negroni for 1/2?', { ...state, unit: 'oz' });
  assert.match(fractionRecipe.text, /half the written spec/);
  assert.match(fractionRecipe.text, /0\.5 oz/);

  const scaleMany = Assistant.answer('Scale the Sour for 2', state);
  assert.ok(scaleMany.followUps.length > 0);
  assert.ok(scaleMany.followUps.every(f => f.endsWith(' for 2')));

  const recipeMany = Assistant.answer('How do I make a Sour for 3?', state);
  assert.ok(recipeMany.followUps.length > 0);
  assert.ok(recipeMany.followUps.every(f => f.endsWith(' for 3?')));

  const customWithNote = {
    ...state,
    unit: 'oz',
    customRecipes: [{
      id: 'cloud-nine',
      name: 'Cloud Nine',
      method: 'Shaken',
      glass: 'Coupe',
      garnish: 'Lemon twist',
      instructions: 'Shake and strain.',
      ingredients: [{ id: 'gin', name: 'Gin', amount: 2, unit: 'oz', optional: false, note: 'chilled' }],
    }],
  };
  const noteReply = Assistant.answer('Scale the Cloud Nine for 4', customWithNote);
  assert.match(noteReply.text, /Cloud Nine for 4 servings:/);
  assert.match(noteReply.text, /8 oz Gin \(chilled\)/);

  const capped = Assistant.answer('Scale Negroni for 50', state);
  assert.match(capped.text, /scales up to 24 servings/);

  const badServings = Assistant.answer('Scale Negroni for 0', state);
  assert.match(badServings.text, /greater than zero/);

  const missingReply = Assistant.answer('What am I missing for a Martini?', { ...Demo.defaults(), inventory: ['gin'] });
  assert.match(missingReply.text, /Martini still needs Dry Vermouth/);

  const recipeReply = Assistant.answer('How do I make a Negroni?', state);
  assert.match(recipeReply.text, /Negroni for 1 serving:/);
  assert.match(recipeReply.text, /Stir/i);

  const inventoryReply = Assistant.answer("What's in my bar?", { ...state, shopping: ['dry-vermouth'] });
  assert.match(inventoryReply.text, /In stock \(4\):/);
  assert.match(inventoryReply.text, /On your shopping list \(1\):/);

  const outOfStockReply = Assistant.answer("What's out of stock?", { ...Demo.defaults(), inventory: ['gin', 'sweet-vermouth'] });
  assert.match(outOfStockReply.text, /Not currently in My Bar/);
  const allIDs = Demo.listIngredients(Demo.defaults()).map(item => item.id);
  assert.ok(outOfStockReply.text.includes('Not currently in My Bar (' + (allIDs.length - 2) + ')'));
  assert.match(outOfStockReply.text, new RegExp('And ' + (allIDs.length - 14) + ' more'));
  const campariOut = Assistant.answer("What's out of stock?", {
    ...Demo.defaults(), inventory: allIDs.filter(id => id !== 'campari'),
  });
  assert.match(campariOut.text, /Not currently in My Bar \(1\): Campari\./);

  const allExceptIce = Demo.listIngredients(Demo.defaults()).map(i => i.id).filter(id => id !== 'ice');
  const iceOut = Assistant.answer("What's out of stock?", { ...Demo.defaults(), inventory: allExceptIce });
  assert.match(iceOut.text, /Not currently in My Bar \(1\): Ice\./);

  const dietaryReply = Assistant.answer('Is Negroni safe for nut allergies?', state);
  assert.match(dietaryReply.text, /can't verify allergies/);
  assert.deepEqual(dietaryReply.followUps, []);

  const virginReply = Assistant.answer('How do I make a virgin Margarita?', state);
  assert.match(virginReply.text, /can't verify allergies/);

  const privacyReply = Assistant.answer('Do you send my bar to OpenAI?', state);
  assert.match(privacyReply.text, /does not use an AI model/);

  const cloudPrivacyReply = Assistant.answer('Is my bar stored on the cloud?', state);
  assert.match(cloudPrivacyReply.text, /does not use an AI model or send questions anywhere/);

  const helpReply = Assistant.answer('How does this work?', state);
  assert.match(helpReply.text, /cleared when you close the dialog/);

  // Every returned follow-up must parse to a recognized non-privacy intent.
  for (const reply of [emptyReply, makeReply, focusReply, subReply, scaleMl, missingReply, recipeReply, inventoryReply, outOfStockReply, privacyReply]) {
    for (const follow of reply.followUps) {
      const intent = Assistant.parseIntent(follow);
      assert.notEqual(intent.type, 'unrecognized', `Follow-up not understood: ${follow}`);
      assert.notEqual(intent.type, 'empty', `Follow-up empty: ${follow}`);
      assert.notEqual(intent.type, 'privacy', `Follow-up misrouted to privacy: ${follow}`);
    }
  }
});

test('bar assistant dialog opens, answers questions, appends turns without replacing prior nodes, and clears on close', () => {
  const page = bootTryPage({ compact: false, singleColumn: false });
  const openBtn = page.byId.get('open-assistant');
  const closeBtn = page.byId.get('close-assistant');
  const dialog = page.byId.get('assistant-dialog');
  const log = page.byId.get('assistant-log');
  const form = page.byId.get('assistant-form');
  const input = page.byId.get('assistant-input');

  const appendToLog = log.append.bind(log);
  const assistantReplyTops = [300, 400];
  log.scrollTop = 0;
  log.scrollHeight = 900;
  log.getBoundingClientRect = () => ({ top: 100 });
  log.append = (...nodes) => {
    for (const child of nodes) {
      if (child.className === 'assistant-turn assistant-turn-assistant') {
        child.getBoundingClientRect = () => ({ top: assistantReplyTops.shift() });
      }
    }
    appendToLog(...nodes);
  };

  openBtn.listeners.get('click')[0]();
  assert.ok(log.children.length > 0);
  assert.equal(log.children[0].className, 'assistant-empty');

  input.value = 'Scale the Negroni for 4';
  form.listeners.get('submit')[0]({ preventDefault() {} });
  assert.equal(log.children.length, 2);
  const firstUserNode = log.children[0];
  const firstAssistantNode = log.children[1];
  assert.equal(firstUserNode.className, 'assistant-turn assistant-turn-user');
  assert.equal(firstAssistantNode.className, 'assistant-turn assistant-turn-assistant');
  assert.equal(input.value, '');
  assert.equal(log.scrollTop, 200);
  assert.equal(page.doc.activeElement, input);

  input.value = 'What can I make?';
  form.listeners.get('submit')[0]({ preventDefault() {} });
  assert.equal(log.children.length, 4);
  assert.equal(log.children[0], firstUserNode);
  assert.equal(log.children[1], firstAssistantNode);
  assert.equal(log.scrollTop, 500);

  closeBtn.listeners.get('click')[0]();
  dialog.listeners.get('close')[0]();
  assert.equal(log.children.length, 1);
  assert.equal(log.children[0].className, 'assistant-empty');
  assert.equal(page.doc.activeElement, openBtn);
});

test('feature analytics sends only coarse allowlisted action counts', async () => {
  const sent = [];
  const page = bootTryPage({
    fetchMock(url, options) {
      sent.push({ url, ...options });
      return Promise.resolve({ ok: true });
    },
  });

  assert.equal(sent.length, 1, 'app_open should be recorded once during startup');
  page.byId.get('unit-ml').listeners.get('click')[0]();
  page.byId.get('more').listeners.get('click')[0]();
  assert.equal(sent.length, 3);

  const payloads = [];
  for (const { body } of sent) payloads.push(JSON.parse(body));
  assert.deepEqual(payloads.map(payload => payload.events[0].name), ['app_open', 'unit_toggle', 'serving_scale']);
  assert.ok(sent.every(entry => entry.url === '/api/analytics' && entry.credentials === 'omit'));
  assert.ok(sent.every(entry => entry.referrerPolicy === 'no-referrer'));
  const serialized = payloads.map(payload => JSON.stringify(payload)).join('\n');
  assert.deepEqual(Object.keys(payloads[0].events[0]).sort(), ['name', 'path']);
  assert.doesNotMatch(serialized, /negroni|lime|gin|question|inventory/i);
});

test('analytics Pages Function accepts only valid coarse event batches', async () => {
  const moduleUrl = pathToFileURL(path.join(__dirname, '..', 'functions', 'api', 'analytics.js'));
  const { onRequestPost, onRequest } = await import(moduleUrl);
  const writes = [];
  const env = {
    FEATURE_ANALYTICS: {
      writeDataPoint(point) { writes.push(point); },
    },
  };
  const request = new Request('https://pourstl.com/api/analytics', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ events: [{ name: 'recipe_view', path: '/try' }] }),
  });
  const response = await onRequestPost({ request, env });
  assert.equal(response.status, 202);
  assert.equal(writes.length, 1);
  assert.deepEqual(writes[0], {
    indexes: ['recipe_view'],
    blobs: ['web_try', '/try', 'production', 'standard'],
    doubles: [1],
  });

  const bad = await onRequestPost({
    request: new Request('https://pourstl.com/api/analytics', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ events: [{ name: 'ingredient_name:gin' }] }),
    }),
    env,
  });
  assert.equal(bad.status, 400);
  assert.equal(writes.length, 1);

  const wrongMediaType = await onRequestPost({
    request: new Request('https://pourstl.com/api/analytics', {
      method: 'POST',
      headers: { 'content-type': 'text/plain; application/json' },
      body: JSON.stringify({ events: [{ name: 'app_open' }] }),
    }),
    env,
  });
  assert.equal(wrongMediaType.status, 415);

  const preview = await onRequestPost({
    request: new Request('https://devin-feature-analytics-web.pourstl.pages.dev/api/analytics', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ events: [{ name: 'app_open' }] }),
    }),
    env,
  });
  assert.equal(preview.status, 202);
  assert.equal(writes[1].blobs[2], 'preview');

  const headless = await onRequestPost({
    request: new Request('https://pourstl.com/api/analytics', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'user-agent': 'Mozilla/5.0 HeadlessChrome/142.0.0.0 Safari/537.36',
      },
      body: JSON.stringify({ events: [{ name: 'app_open' }] }),
    }),
    env,
  });
  assert.equal(headless.status, 202);
  assert.equal(writes[2].blobs[3], 'headless_automation');

  const oversizedStream = new ReadableStream({
    start(controller) {
      controller.enqueue(new TextEncoder().encode(' '.repeat(2048)));
      controller.enqueue(new TextEncoder().encode(' '.repeat(2049)));
      controller.close();
    },
  });
  const oversized = await onRequestPost({
    request: new Request('https://pourstl.com/api/analytics', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: oversizedStream,
      duplex: 'half',
    }),
    env,
  });
  assert.equal(oversized.status, 413);
  assert.equal(writes.length, 3);
  assert.equal(onRequest().status, 405);
});

test('feature analytics counts the first visible open and skips reset and no-op changes', () => {
  const names = [];
  const page = bootTryPage({
    visibilityState: 'hidden',
    fetchMock(_url, { body }) {
      names.push(JSON.parse(body).events[0].name);
      return Promise.resolve({ ok: true });
    },
  });
  const click = id => page.byId.get(id).listeners.get('click')[0]();

  assert.deepEqual(names, []);
  page.documentListeners.get('visibilitychange')();
  assert.deepEqual(names, []);
  page.doc.visibilityState = 'visible';
  page.documentListeners.get('visibilitychange')();
  assert.equal(page.documentListeners.has('visibilitychange'), false);

  click('less');
  click('unit-oz');
  click('starter-bar');
  click('starter-bar');
  click('reset');
  click('less');
  click('more');
  assert.deepEqual(names, ['app_open', 'my_bar_add', 'serving_scale']);
});

test('a shared recipe link opens that recipe and ignores unknown ones', () => {
  const selected = page => page.byId.get('recipes').children
    .find(button => button.getAttribute('aria-current') === 'true').dataset.recipe;
  assert.equal(selected(bootTryPage()), 'negroni');
  assert.equal(selected(bootTryPage({ search: '?recipe=corpse-reviver-2' })), 'corpse-reviver-2');
  assert.equal(selected(bootTryPage({ search: '?recipe=not-a-drink' })), 'negroni');

  // On a phone the recipe sits below the list, so a link has to bring it into view.
  const phone = bootTryPage({ compact: true, singleColumn: true, search: '?recipe=paloma' });
  assert.equal(phone.doc.activeElement, phone.byId.get('recipe-title'));
  const plain = bootTryPage({ compact: true, singleColumn: true });
  assert.equal(plain.byId.get('recipe-title').focusCount, 0);
});

test('every classic in the iPhone app has a page a shared link can open', () => {
  const seed = fs.readFileSync(path.join(__dirname, '..', 'PourSTL', 'Services', 'SeedData.swift'), 'utf8');
  const names = [...seed.matchAll(/SeedRecipe\(\s*name: ("(?:[^"\\]|\\.)+")/g)].map(match => JSON.parse(match[1]));
  // The same rule as RecipeLink in PourSTLApp.swift and slug() in export_web_catalog.py.
  const id = name => name.normalize('NFKD').replace(/[^\x00-\x7f]/g, '').toLowerCase().replace(/'/g, '').split(/[^a-z0-9]+/).filter(Boolean).join('-');
  assert.equal(names.length, Demo.recipes.length);
  assert.deepEqual(names.filter(name => Demo.resolveRecipe(id(name))?.name !== name), []);
});

test('recipe views count selections and single-column jumps to the detail', () => {
  const names = [];
  const fetchMock = (_url, { body }) => {
    names.push(JSON.parse(body).events[0].name);
    return Promise.resolve({ ok: true });
  };
  const clickRecipe = (page, selected) => page.byId.get('recipes').children
    .find(button => button.getAttribute('aria-current') === String(selected)).listeners.get('click')[0]();

  const desktop = bootTryPage({ fetchMock });
  clickRecipe(desktop, true);
  assert.deepEqual(names, ['app_open']);
  clickRecipe(desktop, false);
  clickRecipe(desktop, true);
  assert.deepEqual(names, ['app_open', 'recipe_view']);

  const phone = bootTryPage({ compact: true, singleColumn: true, fetchMock });
  clickRecipe(phone, true);
  assert.deepEqual(names, ['app_open', 'recipe_view', 'app_open', 'recipe_view']);
});

const onlineTick = () => new Promise(resolve => setImmediate(resolve));
function fixtureOnline({ secureContext = true, capability = { enabled: true, sessionReady: true }, post, issuer, agent = false, agentPost, saved = {} } = {}) {
  const sent = [], telemetry = [], agentSent = [];
  const page = bootTryPage({ secureContext, initialState: { ...Demo.defaults(), inventory: ['gin'], shopping: ['campari'], customRecipes: [], ...saved },
    fetchMock(url, options) {
      if (url === '/api/analytics') { telemetry.push(options.body); return Promise.resolve({ ok: true }); }
      if (url === '/api/bartender-agent') {
        agentSent.push({ url, ...options });
        return options.method === 'GET' ? Promise.resolve(Response.json({ agent })) : agentPost(options);
      }
      sent.push({ url, ...options });
      if (url === '/api/bartender-session') {
        if (!issuer) throw new Error('Unexpected session issuance');
        return issuer(options);
      }
      if (url !== '/api/bartender') throw new Error('Unexpected network destination');
      if (options.method === 'GET') return Promise.resolve(Response.json(typeof capability === 'function' ? capability() : capability));
      return post ? post(options) : Promise.resolve(Response.json({ answer: '<b>Online answer</b>\nSecond line' }));
    }
  });
  return {
    page, sent, telemetry, agentSent, stopOffering() { agent = false; },
    el: id => page.byId.get(id),
    open() { this.el('open-assistant').listeners.get('click')[0](); },
    consent(on) { this.el('assistant-online-consent').checked = on; this.el('assistant-online-consent').listeners.get('change')[0](); },
    ask(q) { this.el('assistant-input').value = q; this.el('assistant-form').listeners.get('submit')[0]({preventDefault(){}}); },
    close() { this.el('close-assistant').listeners.get('click')[0](); },
    last() { return this.el('assistant-log').children.at(-1); },
  };
}
test('online option is hidden without valid server capability, even if checkbox is programmatically checked', async () => {
  for (const capability of [{enabled:false,sessionReady:false},{enabled:true,sessionReady:false},{enabled:true,sessionReady:true,unexpected:'bad'}]) {
    const f=fixtureOnline({capability});
    f.open();
    assert.equal(f.el('assistant-online-option').hidden,true);
    await onlineTick();
    assert.equal(f.el('assistant-online-option').hidden,true);
    f.consent(true);f.ask('Scale the Negroni for 4');
    assert.equal(f.sent.filter(x=>x.method==='POST').length,0);
    assert.equal(f.last().children[1].textContent,Assistant.ON_DEVICE_NOTE);
  }
  const insecure=fixtureOnline({secureContext:false}); insecure.open(); await onlineTick();
  assert.equal(insecure.sent.length,0); assert.equal(insecure.el('assistant-online-option').hidden,true);
});
test('verified capability is still unchecked; explicit consent sends only exact gateway question metadata', async () => {
  const f=fixtureOnline();
  f.open(); await onlineTick();
  assert.equal(f.el('assistant-online-option').hidden,false);
  assert.equal(f.el('assistant-online-consent').checked,false);
  const get=f.sent[0]; assert.equal(get.method,'GET'); assert.equal(get.body,undefined);
  f.ask('Scale the Negroni for 4'); assert.equal(f.sent.length,1);
  f.consent(true);
  f.ask('What can I make?'); assert.equal(f.sent.length,1,'inventory stays local');
  f.ask('Is Negroni safe for nut allergies?'); assert.equal(f.sent.length,1,'dietary guard stays local');
  f.ask('Do you upload my bar?'); assert.equal(f.sent.length,1,'privacy answer stays local');
  f.ask('Explain shaking technique'); assert.equal(f.el('assistant-send').disabled,true);
  f.ask('duplicate pending turn'); assert.equal(f.sent.length,2);
  await onlineTick();
  const first=f.sent[1];assert.equal(first.url,'/api/bartender');
  assert.equal(first.credentials,'same-origin');assert.equal(first.mode,'same-origin');assert.equal(first.redirect,'error');assert.equal(first.cache,'no-store');
  assert.equal(first.headers.Authorization,undefined);
  const data=JSON.parse(first.body);assert.deepEqual(Object.keys(data).sort(),['conversationId','question','requestDay','requestId']);
  assert.equal(data.question,'Explain shaking technique');
  assert.match(data.conversationId,/^[0-9a-f-]{36}$/i);assert.match(data.requestId,/^[0-9a-f-]{36}$/i);
  assert.notEqual(data.requestId,data.conversationId);assert.match(data.requestDay,/^\d{4}-\d{2}-\d{2}$/);
  assert.equal(f.last().children[1].textContent,'OmniAgent · online AI');
  assert.equal(f.last().children[0].children[0].textContent,'<b>Online answer</b>');
  assert.equal(f.last().children[0].children[1].tagName,'BR');
  assert.equal(f.el('assistant-send').disabled,false);
  f.ask('Scale the Negroni for 3'); await onlineTick();
  const second=JSON.parse(f.sent[2].body);assert.equal(second.conversationId,data.conversationId);assert.notEqual(second.requestId,data.requestId);
  assert.doesNotMatch(JSON.stringify(f.telemetry),/Explain shaking|conversationId|requestId|Online answer/);
  f.close(); f.open(); await onlineTick(); assert.equal(f.el('assistant-online-consent').checked,false);
  f.consent(true);f.ask('Explain stirring technique');await onlineTick();
  assert.notEqual(JSON.parse(f.sent.at(-1).body).conversationId,data.conversationId);
  assert.doesNotMatch(JSON.stringify([...f.page.storage.values()]),/Explain shaking|conversationId|Online answer/);
});
test('online deny, unavailable or malformed response falls back once and hides the opt-in', async () => {
  for (const response of [Response.json({error:'no'},{status:401}),Response.json({error:'unavailable'},{status:503}),Response.json({answer:'',extra:'bad'}),Response.json({answer:'x'.repeat(4001)}),new Response('<html>not-json</html>')]) {
    const f=fixtureOnline({post:()=>Promise.resolve(response)});
    f.open();await onlineTick();f.consent(true);f.ask('Scale the Negroni for 4');await onlineTick();
    assert.equal(f.sent.length,2);assert.match(f.last().children[1].textContent,/OmniAgent unavailable; local answer instead/);
    assert.equal(f.el('assistant-online-option').hidden,true);assert.equal(f.el('assistant-send').disabled,false);
    f.ask('Scale the Martini for 2');assert.equal(f.sent.length,2);
  }
});
test('online timeout aborts and falls back without retry; late replies after close are ignored', async () => {
  let resolveLate, signal;
  const f=fixtureOnline({post:options=>{signal=options.signal;return new Promise(resolve=>{resolveLate=resolve;});}});
  f.open();await onlineTick();f.consent(true);f.ask('Scale the Negroni for 4');
  const deadline=[...f.page.timeouts.values()].at(-1);deadline();await onlineTick();
  assert.equal(signal.aborted,true);
  assert.match(f.last().children[1].textContent,/local answer instead/);assert.equal(f.sent.length,2);
  resolveLate(Response.json({answer:'Late private answer'}));await onlineTick();
  assert.match(f.last().children[1].textContent,/local answer instead/);
  let resolveClose;
  const g=fixtureOnline({post:options=>{signal=options.signal;return new Promise(resolve=>{resolveClose=resolve;});}});
  g.open();await onlineTick();g.consent(true);g.ask('Explain stirring');
  g.close();assert.equal(signal.aborted,true);
  g.open();await onlineTick();resolveClose(Response.json({answer:'Stale online reply'}));await onlineTick();
  assert.equal(g.last().className,'assistant-empty'); assert.equal(g.el('assistant-online-consent').checked,false);
});
test('withdrawing consent mid-request aborts local waiting and renders a local answer, not a late remote answer', async () => {
  let resolve, signal;
  const f=fixtureOnline({post:options=>{signal=options.signal;return new Promise(r=>{resolve=r;});}});
  f.open();await onlineTick();f.consent(true);f.ask('Scale the Negroni for 4');
  f.consent(false);assert.equal(signal.aborted,true);
  assert.match(f.last().children[1].textContent,/local answer instead/);resolve(Response.json({answer:'Late online answer'}));await onlineTick();
  assert.match(f.last().children[1].textContent,/local answer instead/);assert.equal(f.el('assistant-send').disabled,false);
});


const issuerCapability = { enabled:false, sessionReady:false, challengeReady:true, sitekey:'fixture-public-sitekey' };
function fixtureChallenge({ issuer, recheck = {enabled:true,sessionReady:true}, post, capability = issuerCapability, secureContext = true, ...rest } = {}) {
  let getCount = 0;
  let expired = false;
  const f=fixtureOnline({...rest, secureContext, post, capability:()=> (++getCount === 1 || expired ? capability : recheck),
    issuer: issuer || (()=>{ expired=false; return Promise.resolve(Response.json({sessionReady:true})); }) });
  const widgets=[], removed=[];
  f.page.win.turnstile={
    // Match the provider: an async/defer script rejects ready(). The load event is sufficient.
    ready(fn){const script=f.page.doc.head.children[0];if(script?.async||script?.defer)throw new Error('Turnstile ready() cannot be used with async/defer');fn();},
    render(el,opts){const id='fixture-widget-'+widgets.length;widgets.push({el,opts,id});return id;},
    remove(id){removed.push(id);}
  };
  return Object.assign(f,{widgets,removed, expired(){expired=true;}, load(){const script=f.page.doc.head.children[0];assert.ok(script);script.listeners.get('load')[0]();return script;}});
}

test('challenge is explicit opt-in only; local mode remains available while verification is pending', async () => {
  const f=fixtureChallenge();f.open();await onlineTick();
  assert.equal(f.el('assistant-online-option').hidden,false);
  assert.equal(f.el('assistant-challenge-notice').hidden,false);
  assert.equal(f.el('assistant-online-consent').checked,false);
  assert.equal(f.page.doc.head.children.length,0);
  f.ask('Scale the Negroni for 4');
  assert.equal(f.sent.length,1);
  f.consent(true);
  const script=f.page.doc.head.children[0];
  assert.equal(script.src,'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit');
  assert.equal(script.referrerPolicy,'no-referrer');
  assert.equal(f.el('assistant-challenge-widget').hidden,false);
  f.ask('Explain the shaking technique');assert.equal(f.sent.length,1);
  assert.equal(f.el('assistant-send').disabled,false);
  f.load();
  const {el,opts,id}=f.widgets[0];
  assert.equal(el,f.el('assistant-challenge-widget'));
  assert.equal(opts.sitekey,issuerCapability.sitekey);assert.equal(opts.action,'bartender_session');
  assert.equal(opts['response-field'],false);assert.equal(opts.retry,'never');
  assert.equal(opts['refresh-expired'],'never');
  opts.callback('fixture-token-one');
  opts.callback('fixture-token-duplicate');
  await onlineTick();
  const issue=f.sent[1];
  assert.equal(issue.url,'/api/bartender-session');assert.equal(issue.method,'POST');
  assert.equal(issue.credentials,'same-origin');assert.equal(issue.mode,'same-origin');assert.equal(issue.redirect,'error');
  assert.equal(issue.headers.Authorization,undefined);
  assert.deepEqual(JSON.parse(issue.body),{turnstileToken:'fixture-token-one',consent:'cloud-bartender-v1'});
  assert.equal(f.sent[2].url,'/api/bartender');assert.equal(f.sent[2].method,'GET');
  assert.equal(f.el('assistant-online-consent').checked,true);
  assert.equal(f.el('assistant-challenge-widget').hidden,true);
  assert.equal(f.el('assistant-challenge-notice').hidden,true);
  assert.deepEqual(f.removed,[id]);assert.equal(f.page.doc.head.children.length,0);
  opts.callback('fixture-token-late');assert.equal(f.sent.length,3);
  f.ask('Explain the stirring technique');await onlineTick();
  assert.equal(f.sent.length,4);
  assert.equal(f.sent[3].url,'/api/bartender');
  assert.deepEqual(Object.keys(JSON.parse(f.sent[3].body)).sort(),['conversationId','question','requestDay','requestId']);
  assert.doesNotMatch(JSON.stringify(f.telemetry),/fixture-token|consent|Explain the/);
  assert.doesNotMatch(JSON.stringify([...f.page.storage.values()]),/fixture-token|cloud-bartender-v1|Explain the/);
});

test('malformed or disabled challenge capability cannot load a third-party script',async()=>{
  for(const capability of [
    {...issuerCapability,sitekey:'https://evil.invalid/script'},
    {...issuerCapability,sitekey:'x'.repeat(129)},
    {...issuerCapability,unexpected:true},
    {...issuerCapability,challengeReady:false},
    {...issuerCapability,enabled:true},
  ]){
    const f=fixtureChallenge({capability});f.open();await onlineTick();f.consent(true);
    assert.equal(f.page.doc.head.children.length,0);assert.equal(f.el('assistant-online-option').hidden,true);
    f.ask('Scale Negroni for 4');assert.equal(f.sent.length,1);
  }
  const f=fixtureChallenge({secureContext:false});f.open();await onlineTick();f.consent(true);
  assert.equal(f.sent.length,0);assert.equal(f.page.doc.head.children.length,0);
});

test('verification fails closed on invalid token, rejected issuer or unsuccessful capability recheck',async()=>{
  for(const response of [Response.json({error:'deny'},{status:403}),Response.json({sessionReady:true,unexpected:true}),Response.json({sessionReady:false})]){
    const f=fixtureChallenge({issuer:()=>Promise.resolve(response)});f.open();await onlineTick();f.consent(true);f.load();
    f.widgets[0].opts.callback('fixture-token');await onlineTick();
    assert.equal(f.sent.length,2);
    assert.equal(f.el('assistant-online-option').hidden,true);assert.equal(f.el('assistant-send').disabled,false);
    f.ask('Explain stirring');assert.equal(f.sent.length,2);
    assert.equal(f.el('assistant-challenge-widget').hidden,true);
  }
  const f=fixtureChallenge({recheck:{enabled:false,sessionReady:false}});f.open();await onlineTick();f.consent(true);f.load();
  f.widgets[0].opts.callback('fixture-token');await onlineTick();
  assert.equal(f.sent.length,3);assert.equal(f.el('assistant-online-option').hidden,true);
  f.ask('Explain stirring');assert.equal(f.sent.length,3);
  const g=fixtureChallenge();g.open();await onlineTick();g.consent(true);g.load();
  g.widgets[0].opts.callback('x '.repeat(1025));await onlineTick();
  assert.equal(g.sent.length,1);assert.equal(g.el('assistant-online-option').hidden,true);
});

test('incomplete Turnstile API fails closed and preserves local mode', async()=>{
  const f=fixtureChallenge();f.open();await onlineTick();f.consent(true);
  const validApi=f.page.win.turnstile;
  f.page.win.turnstile={render:validApi.render};f.load();
  assert.equal(f.widgets.length,0);assert.equal(f.sent.length,1);
  assert.equal(f.el('assistant-online-option').hidden,true);
  assert.equal(f.el('assistant-challenge-widget').hidden,true);
  f.ask('Explain stirring');assert.equal(f.sent.length,1);
});

test('challenge cancellation, script errors, and timeout remove widget and ignore late callbacks',async()=>{
  const f=fixtureChallenge();f.open();await onlineTick();f.consent(true);
  const script=f.page.doc.head.children[0];f.consent(false);
  script.listeners.get('load')[0]();assert.equal(f.widgets.length,0);assert.equal(f.sent.length,1);
  assert.equal(f.page.doc.head.children.length,0);
  for(const mode of ['error','expired-callback','timeout-callback','deadline']){
    const g=fixtureChallenge();g.open();await onlineTick();g.consent(true);
    const challengeDeadline=[...g.page.timeouts.values()].at(-1);
    if(mode==='error')g.page.doc.head.children[0].listeners.get('error')[0]();
    else {g.load();if(mode==='deadline')challengeDeadline();else g.widgets[0].opts[mode]();}
    assert.equal(g.el('assistant-online-option').hidden,true);assert.equal(g.el('assistant-challenge-widget').hidden,true);
    if(g.widgets.length)g.widgets[0].opts.callback('late-token');
    await onlineTick();assert.equal(g.sent.length,1);
  }
  let resolveIssue, signal;
  const g=fixtureChallenge({issuer:options=>{signal=options.signal;return new Promise(resolve=>{resolveIssue=resolve;});}});
  g.open();await onlineTick();g.consent(true);g.load();g.widgets[0].opts.callback('fixture-token');
  g.close();assert.equal(signal.aborted,true);resolveIssue(Response.json({sessionReady:true}));await onlineTick();
  assert.equal(g.sent.length,2);assert.equal(g.el('assistant-online-option').hidden,true);
  assert.equal(g.page.doc.head.children.length,0);
});

test('session expiry disables further online use and aborts pending inference without retry',async()=>{
  let resolve, signal;
  const f=fixtureChallenge({post:options=>{signal=options.signal;return new Promise(r=>{resolve=r;});}});
  f.open();await onlineTick();f.consent(true);f.load();f.widgets[0].opts.callback('fixture-token');await onlineTick();
  const expiry=[...f.page.timeouts.values()].at(-1);
  f.ask('Scale the Negroni for 4');assert.equal(f.sent.length,4);
  expiry();assert.equal(signal.aborted,true);assert.equal(f.el('assistant-online-option').hidden,true);
  assert.match(f.last().children[1].textContent,/local answer instead/);
  resolve(Response.json({answer:'Expired online answer'}));await onlineTick();
  assert.match(f.last().children[1].textContent,/local answer instead/);
  f.ask('Explain stirring');assert.equal(f.sent.length,4);
});

test('Turnstile CSP limits new permission to official script and frame origin',()=>{
  const headers=fs.readFileSync(path.join(__dirname,'..','website','_headers'),'utf8');
  assert.match(headers,/script-src 'self' https:\/\/static\.cloudflareinsights\.com https:\/\/challenges\.cloudflare\.com;/);
  assert.match(headers,/frame-src https:\/\/challenges\.cloudflare\.com; frame-ancestors 'none';/);
  assert.match(headers,/connect-src 'self' https:\/\/cloudflareinsights\.com;/);
  assert.match(headers,/default-src 'none';/);assert.match(headers,/form-action 'none';/);
});

// OmniAgent acting on the visitor's bar through the page.
const settle = async () => { for (let i = 0; i < 25; i += 1) await onlineTick(); };
const calls = (...list) => ({ calls: list.map(([name, input = {}]) => ({ name, input })) });
const allText = element => [element.textContent, ...(element.children || []).map(allText)].join(' ').replace(/\s+/g, ' ').trim();
const findAll = (element, test) => [...(test(element) ? [element] : []), ...(element.children || []).flatMap(child => findAll(child, test))];
const press = (element, label) => {
  const button = findAll(element, node => node.tagName === 'BUTTON').find(node => node.textContent === label);
  assert.ok(button, 'No button called ' + label);
  button.listeners.get('click')[0]();
};
function withAgent(make, { replies = [], ...options } = {}) {
  const f = make({ agent: true, ...options, agentPost: request => {
    const next = replies.shift();
    return typeof next === 'function' ? next(request) : Promise.resolve(next instanceof Response ? next : Response.json(next));
  } });
  return Object.assign(f, {
    replies,
    allow(on = true) { this.el('assistant-agent-consent').checked = on; this.el('assistant-agent-consent').listeners.get('change')[0](); },
    turns: () => f.agentSent.filter(request => request.method === 'POST').map(request => JSON.parse(request.body)),
    log: () => f.el('assistant-log'),
    saved: () => JSON.parse(f.page.storage.get('pour.browser-demo.v1')),
    async start() { this.open(); await settle(); this.allow(); return this; },
  });
}
const fixtureAgent = options => withAgent(fixtureOnline, options);

test('the bar option appears only when the server offers it, and starts unticked', async () => {
  for (const agent of [false, 'true', undefined]) {
    const f = fixtureAgent({ agent });
    f.open(); await settle();
    assert.equal(f.el('assistant-online-option').hidden, false);
    assert.equal(f.el('assistant-agent-option').hidden, true);
  }
  const off = fixtureAgent({ capability: { enabled: false, sessionReady: false } });
  off.open(); await settle();
  assert.equal(off.el('assistant-agent-option').hidden, true);
  const f = fixtureAgent();
  f.open(); await settle();
  assert.equal(f.el('assistant-agent-option').hidden, false);
  assert.equal(f.el('assistant-agent-consent').checked, false);
  assert.equal(f.agentSent.length, 1);
  assert.equal(f.agentSent[0].credentials, 'same-origin');
  assert.equal(f.agentSent[0].redirect, 'error');
});

test('the two choices follow each other, and online mode alone never sends the bar', async () => {
  const f = fixtureAgent();
  f.open(); await settle();
  f.consent(true);
  f.ask('Explain shaking technique'); await settle();
  f.ask('What can I make?'); await settle();
  assert.equal(f.turns().length, 0);
  f.allow();
  assert.equal(f.el('assistant-online-consent').checked, true);
  f.consent(false);
  assert.equal(f.el('assistant-agent-consent').checked, false);
  f.allow();
  assert.equal(f.el('assistant-online-consent').checked, true);
  f.allow(false);
  assert.equal(f.el('assistant-online-consent').checked, true);
  f.close(); f.open(); await settle();
  assert.equal(f.el('assistant-agent-consent').checked, false);
});

test('OmniAgent changes the bar, shows what it did, and undo puts it back', async () => {
  const f = await fixtureAgent({ replies: [
    calls(['add_to_bar', { items: ['Campari', 'Sweet Vermouth'] }]),
    { answer: 'You can now make a **Negroni**.' },
  ] }).start();
  f.ask('I also have Campari and sweet vermouth');
  assert.equal(f.el('assistant-send').hidden, true);
  assert.equal(f.el('assistant-stop').hidden, false);
  await settle();
  const [first, second] = f.turns();
  assert.deepEqual(Object.keys(first).sort(), ['consent', 'requestDay', 'requestId', 'turn']);
  assert.equal(first.consent, 'bar-agent-v1');
  assert.equal(first.requestDay, new Date().toISOString().slice(0, 10));
  assert.notEqual(first.requestId, second.requestId);
  assert.deepEqual(first.turn.bar.stocked, ['Gin']);
  assert.deepEqual(second.turn.rounds[0][0].result.added, ['Campari', 'Sweet Vermouth']);
  assert.deepEqual(f.saved().inventory, ['gin', 'campari', 'sweet-vermouth']);

  const [asked, change, reply] = f.log().children;
  assert.match(allText(asked), /I also have Campari/);
  assert.match(allText(change), /Added Campari and Sweet Vermouth to My Bar Undo/);
  assert.match(allText(reply), /You can now make a Negroni\. OmniAgent · online AI/);
  assert.equal(f.el('assistant-send').hidden, false);
  assert.equal(f.el('assistant-stop').hidden, true);
  assert.equal(f.page.doc.activeElement, f.el('assistant-input'));

  press(change, 'Undo');
  assert.deepEqual(f.saved().inventory, ['gin']);
  assert.match(allText(change), /Undone/);
  assert.equal(findAll(change, node => node.tagName === 'BUTTON').length, 0);
  assert.doesNotMatch(JSON.stringify(f.telemetry), /Campari|Negroni|requestId/);
});

test('an opened recipe is shown as a card, and View recipe goes to it on the page', async () => {
  const f = await fixtureAgent({ replies: [calls(['open_recipe', { drink: 'Negroni', servings: 2, unit: 'oz' }]), { answer: 'Here it is.' }] }).start();
  f.ask('Show me a Negroni for 2'); await settle();
  const card = f.log().children[1];
  assert.match(allText(card), /Negroni 2 servings/);
  assert.match(allText(card), /2 oz Gin/);
  assert.match(allText(card), /Missing: Campari, Sweet Vermouth/);
  assert.equal(f.saved().servings, 2);
  let closed = 0;
  f.el('assistant-dialog').close = () => { closed += 1; };
  press(card, 'View recipe');
  assert.equal(closed, 1);
  assert.equal(f.page.doc.activeElement, f.el('recipe-title'));
});

test('a drink named in the answer can be opened with one tap and no request', async () => {
  const f = await fixtureAgent({ replies: [calls(['find_drinks', { search: 'daiquiri' }]), { answer: 'Try a Daiquiri.' }] }).start();
  f.ask('Something with rum'); await settle();
  press(f.last(), 'Open Daiquiri');
  assert.equal(f.saved().selected, 'daiquiri');
  assert.match(allText(f.last()), /Daiquiri 1 serving/);
  assert.equal(f.turns().length, 2);
});

test('deleting waits for the visitor and starts on the safe button', async () => {
  const own = { id: 'custom-7d8cc6b0-4650-4b35-a9b7-a465a1e3352d', name: 'House Fizz', instructions: 'Shake.', ingredients: [{ name: 'Gin', amount: 1, unit: 'oz' }] };
  const run = async choice => {
    const f = await fixtureAgent({ saved: { customRecipes: [own] }, replies: [calls(['delete_recipe', { drink: 'House Fizz' }]), { answer: 'OK.' }] }).start();
    f.ask('Delete my House Fizz'); await settle();
    const question = f.last();
    assert.match(allText(question), /Delete House Fizz\?/);
    assert.equal(f.page.doc.activeElement.textContent, 'Cancel');
    assert.equal(f.turns().length, 1);
    press(question, choice); await settle();
    assert.equal(findAll(question, node => node.tagName === 'BUTTON').length, 0);
    return f;
  };
  const kept = await run('Cancel');
  assert.equal(kept.saved().customRecipes.length, 1);
  assert.match(kept.turns()[1].turn.rounds[0][0].result.error, /said no/i);
  const deleted = await run('Delete');
  assert.equal(deleted.saved().customRecipes.length, 0);
});

test('allergy, diet, medicine and age questions are recognised in ordinary words', () => {
  for (const question of [
    'Does this have gluten?', 'Does it contain nuts?', 'Is there dairy in a White Russian?', 'Any peanuts in this?', 'Is it made with wheat?',
    'I am breastfeeding, what can I drink?', 'I take antidepressants, is gin ok?', 'Can I mix this with my meds?', 'Is it keto friendly?',
    'Can my kid have a sip?', 'A drink for underage guests', 'I have a peanut allergy', 'Is this vegan?',
  ]) assert.equal(Assistant.parseIntent(question).type, 'unsupportedDietaryRequest', question);
  for (const question of [
    'I have peanut butter whiskey', 'I bought a wheat beer', 'Add coconut cream to my bar', 'Something with nutmeg', 'Add hazelnut liqueur',
    'Show me a Painkiller', 'Show me a Penicillin', 'Show me the Modern Medicine', 'Which sours have egg white?', 'I ran out of milk',
  ]) assert.notEqual(Assistant.parseIntent(question).type, 'unsupportedDietaryRequest', question);
});

test('allergy and privacy questions are always answered here', async () => {
  const f = await fixtureAgent().start();
  f.ask('Is a Negroni safe for a nut allergy?');
  assert.match(allText(f.last()), /can't verify allergies/);
  f.ask('Do you upload my bar?');
  assert.match(allText(f.last()), /names in My Bar/);
  await settle();
  assert.equal(f.turns().length, 0);
});

test('earlier questions are not sent when the bar option is turned on later', async () => {
  const f = fixtureAgent({ replies: [{ answer: 'Hello.' }, { answer: 'Again.' }] });
  f.open(); await settle();
  f.ask('What can I make?');
  f.allow();
  f.ask('Hi'); await settle();
  f.ask('And now?'); await settle();
  assert.deepEqual(f.turns()[0].turn.history, []);
  assert.deepEqual(f.turns()[1].turn.history, [{ from: 'visitor', text: 'Hi' }, { from: 'omniagent', text: 'Hello.' }]);
});

test('a failed request falls back to the local answer, and a second failure turns OmniAgent off', async () => {
  const down = () => Response.json({ error: 'down' }, { status: 502 });
  const f = await fixtureAgent({ replies: [down(), calls(['add_to_bar', { items: ['Campari'] }]), down(), { answer: 'Back.' }, down(), down()] }).start();
  f.ask('Scale the Negroni for 4'); await settle();
  assert.match(allText(f.last()), /Negroni for 4 servings.*OmniAgent unavailable; local answer instead/);
  assert.equal(f.el('assistant-agent-option').hidden, false);

  const g = await fixtureAgent({ replies: [calls(['add_to_bar', { items: ['Campari'] }]), down()] }).start();
  g.ask('Add Campari'); await settle();
  assert.match(allText(g.last()), /change above is saved/i);
  assert.deepEqual(g.saved().inventory, ['gin', 'campari']);

  const h = await fixtureAgent({ replies: [down(), down()] }).start();
  h.ask('Hi'); await settle();
  h.ask('Hi again'); await settle();
  assert.equal(h.el('assistant-online-option').hidden, true);
  h.ask('Hello?'); await settle();
  assert.equal(h.turns().length, 2);
  assert.equal(h.el('assistant-send').hidden, false);
});

test('Stop and closing the dialog both end a request, and late replies change nothing', async () => {
  let release;
  const wait = () => new Promise(resolve => { release = () => resolve(Response.json(calls(['add_to_bar', { items: ['Campari'] }]))); });
  const f = await fixtureAgent({ replies: [wait, wait] }).start();
  f.ask('Add Campari'); await settle();
  f.el('assistant-stop').listeners.get('click')[0](); await settle();
  assert.match(allText(f.last()), /Stopped\. Nothing was changed\./);
  release(); await settle();
  assert.deepEqual(f.saved()?.inventory ?? ['gin'], ['gin']);
  f.ask('Add Campari'); await settle();
  f.close(); release(); await settle();
  f.open(); await settle();
  assert.equal(f.last().className, 'assistant-empty');
  assert.match(allText(f.el('inventory')), /Gin/);
  assert.equal(findAll(f.el('inventory'), node => node.value === 'campari')[0].checked, false);
});

test('when the five-minute session ends, the next request verifies again and carries on', async () => {
  const f = withAgent(fixtureChallenge, { replies: [{ answer: 'First.' }, { answer: 'Second.' }] });
  f.open(); await settle();
  f.allow(); f.load();
  f.widgets[0].opts.callback('fixture-token-one'); await settle();
  f.ask('Hi'); await settle();
  const expire = [...f.page.timeouts.values()].at(-1);
  expire();
  assert.equal(f.el('assistant-agent-option').hidden, false);
  assert.equal(f.el('assistant-agent-consent').checked, true);
  await settle();
  assert.equal(f.widgets.length, 1, 'nothing happens until the visitor asks');

  f.expired();
  f.ask('Still there?'); await settle();
  assert.equal(f.turns().length, 1);
  assert.equal(f.widgets.length, 2);
  f.widgets[1].opts.callback('fixture-token-two'); await settle();
  assert.equal(f.turns().length, 2);
  assert.deepEqual(f.turns()[1].turn.history.map(entry => entry.text), ['Hi', 'First.']);
  assert.match(allText(f.last()), /Second\./);
});

test('a request refused because the session lapsed early is verified and sent once more', async () => {
  const lapsed = () => { f.expired(); return Promise.resolve(Response.json({ error: 'no' }, { status: 401 })); };
  const f = withAgent(fixtureChallenge, { replies: [lapsed, { answer: 'Hello.' }] });
  f.open(); await settle();
  f.allow(); f.load();
  f.widgets[0].opts.callback('fixture-token-one'); await settle();
  f.ask('Hi'); await settle();
  f.widgets[1].opts.callback('fixture-token-two'); await settle();
  assert.match(allText(f.last()), /Hello\./);
  const [first, second] = f.turns();
  assert.notEqual(first.requestId, second.requestId);
  assert.deepEqual(first.turn, second.turn);
});

test('the bar option stays on for the visit until the visitor turns it off, and opening sends nothing', async () => {
  const f = await fixtureAgent({ replies: [calls(['open_recipe', { drink: 'Negroni' }]), { answer: 'Here it is.' }, { answer: 'Any time.' }] }).start();
  f.ask('Show me the Negroni'); await settle();
  press(f.log(), 'View recipe'); await settle();
  assert.equal(f.last().className, 'assistant-empty');
  f.open();
  assert.equal(f.el('assistant-agent-consent').checked, false, 'not before the server offers it again');
  await settle();
  assert.equal(f.el('assistant-agent-consent').checked, true);
  assert.equal(f.el('assistant-online-consent').checked, true);
  assert.match(allText(f.log()), /Ask OmniAgent to do it/);
  assert.equal(f.turns().length, 2);
  f.ask('Thanks'); await settle();
  assert.deepEqual(f.turns()[2].turn.history, [], 'the closed conversation is gone');
  f.allow(false);
  f.close(); f.open(); await settle();
  assert.equal(f.el('assistant-agent-consent').checked, false);
  assert.equal(f.el('assistant-online-consent').checked, false);

  const g = await fixtureAgent().start();
  g.close(); g.stopOffering(); g.open(); await settle();
  assert.equal(g.el('assistant-agent-option').hidden, true);
  assert.equal(g.el('assistant-online-consent').checked, false);
});

test('reopening after the session ended checks the browser only once something is asked', async () => {
  const f = withAgent(fixtureChallenge, { replies: [{ answer: 'Hello again.' }] });
  f.open(); await settle();
  f.allow(); f.load();
  f.widgets[0].opts.callback('fixture-token-one'); await settle();
  f.close(); f.expired(); f.open(); await settle();
  assert.equal(f.el('assistant-agent-consent').checked, true);
  assert.equal(f.widgets.length, 1);
  f.ask('Hi'); await settle();
  assert.equal(f.widgets.length, 2);
  f.widgets[1].opts.callback('fixture-token-two'); await settle();
  assert.match(allText(f.last()), /Hello again\./);
});

test('turning the bar option off without a session leaves no ticked choice that does nothing', async () => {
  const f = withAgent(fixtureChallenge, {});
  f.open(); await settle();
  f.allow(); f.load();
  f.widgets[0].opts.callback('fixture-token-one'); await settle();
  [...f.page.timeouts.values()].at(-1)();
  f.allow(false);
  assert.equal(f.el('assistant-online-option').hidden, true);
  assert.match(f.el('assistant-online-status').textContent, /session expired/i);

  f.close(); f.expired(); f.open(); await settle();
  f.allow(); f.close(); f.open(); await settle();
  f.allow(false);
  assert.equal(f.el('assistant-online-consent').checked, false);
  f.consent(true);
  assert.equal(f.el('assistant-challenge-widget').hidden, false);
});

test('asking while the browser check is still running waits for it', async () => {
  const f = withAgent(fixtureChallenge, { replies: [{ answer: 'Hello.' }] });
  f.open(); await settle();
  f.allow();
  f.ask('Hi'); await settle();
  assert.equal(f.turns().length, 0);
  f.load(); f.widgets[0].opts.callback('fixture-token'); await settle();
  assert.match(allText(f.last()), /Hello\./);

  const g = withAgent(fixtureChallenge, {});
  g.open(); await settle();
  g.allow();
  g.ask('Scale the Negroni for 4'); await settle();
  g.page.doc.head.children[0].listeners.get('error')[0](); await settle();
  assert.match(allText(g.last()), /Negroni for 4 servings.*local answer instead/);
  assert.equal(g.el('assistant-send').hidden, false);
});

test('a timer started by asking runs on the page and says when it is done', async () => {
  const f = await fixtureAgent({ replies: [calls(['start_timer', { seconds: 30 }]), { answer: 'Stir away.' }] }).start();
  f.ask('Time 30 seconds'); await settle();
  assert.equal(f.el('timer-running').hidden, false);
  const line = f.log().children[1];
  assert.match(allText(line), /Started a 30-second timer/);
  press(line, 'Stop timer');
  assert.equal(f.el('timer-running').hidden, true);
});

// The agent's own tests run with the page's.
require('./test_bar_agent.cjs');
